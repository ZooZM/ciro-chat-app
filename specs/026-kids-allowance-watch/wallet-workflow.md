# Wallet workflow: technical reference (feature 026)

How money moves in the Ciro backend: the ledger schemas, what every prop is
responsible for, what each service calls, and the end-to-end flows built on
top of them.

- **Scope:** `chat-app-backend` (NestJS + Mongoose + Redis). Paths below are
  relative to `chat-app-backend/src/modules/` unless they start with `src/`.
- **Source of truth:** the code. Spec references (`FR-…`, `R…`, data-model §…)
  point to `specs/026-kids-allowance-watch/`.
- **Verified against the code on 2026-11-23.** If you change a flow, update the
  matching section here.

---

## 1. The model in one page

| Rule | How it is enforced |
|---|---|
| Money is **integer halalas** in **SAR**, never a float. | `Number.isSafeInteger` validators on every amount prop; `LedgerService.post` rejects non-integers; the `currency` prop only accepts `'SAR'`. |
| **Double entry.** One movement = one `LedgerEntry` that debits one account and credits another, for the same amount. | `LedgerService.post` writes exactly one entry and two guarded `$inc`s. |
| Balances are a **cache** of Σcredits − Σdebits. | `ledger_accounts.balanceHalalas` changes only in the same Mongo transaction that inserts the entry. A nightly reconciliation proves cache = ledger. |
| The ledger is **append-only**. | Mongoose hooks on `LedgerEntry` throw on update/replace/delete. Fixes are new entries. |
| Every movement is **idempotent**. | Unique `idempotencyKey` on `ledger_entries`. A replay returns the original entry and writes nothing. |
| Nobody writes the ledger directly. | Other modules only call `WalletService`. `LedgerAccountsRepository` is not exported at all. `LedgerEntriesRepository` is exported only so read models (summaries, the activity feed) and tests can query entries; nothing but `LedgerService` inserts into it. |
| Money needs **multi-document transactions**. | `LedgerHealthService` checks at boot that MongoDB is a replica set. If not, every money route answers `503 LEDGER_UNAVAILABLE`. |

### Who owes what: the account graph

```mermaid
flowchart LR
  SIM["system: simulation_funding (dev only)"] -- simulated_funding --> PW
  MIG["system: fuel_migration"] -- migration_opening --> PW
  PW["user_wallet (parent)"] -- "top_up / allowance_payout / request_approval" --> CB
  CB["child_balance (linked child)"] -- "pull_back / unlink_return" --> PW
  CB -- purchase --> SET["system: card_settlement"]
  SET -- "refund / purchase_reversal" --> CB
  SET -- "refund / reversal after unlink" --> PW
  CB <-- clearing_adjustment --> SET
```

- A parent's `user_wallet` is the funding source for everything a child gets.
- A linked child spends from `child_balance` with the card. Each purchase
  moves the money to the `card_settlement` house account.
- System accounts are the "other side" of movements that start or end outside
  the app. They are allowed to go negative.

---

## 2. Schemas and what each prop does

### 2.1 `LedgerAccount`: collection `ledger_accounts`
File: `wallet/schemas/ledger-account.schema.ts`

One document per place that can hold money.

| Prop | Type | Responsibility |
|---|---|---|
| `kind` | `'user_wallet' \| 'child_balance' \| 'system'` | The role of the account. `user_wallet`: a person's shared Ciro wallet (parents pay allowances from it). `child_balance`: the spendable balance of a linked child, the one the card draws on. `system`: a house counterparty. |
| `ownerUserId` | `ObjectId → User` | Who owns it. **Required unless `kind = 'system'`.** |
| `systemCode` | `'card_settlement' \| 'simulation_funding' \| 'fuel_migration'` | Names a system account. **Required when `kind = 'system'`.** |
| `currency` | `'SAR'` | Single currency. Stored so a future second currency is a schema change, not a data migration. |
| `balanceHalalas` | safe integer | **Cached** Σcredits − Σdebits over `ledger_entries`. The only field the guarded `debit`/`credit` update. Never set directly. |
| `allowNegative` | boolean | Lets the guarded debit take the balance below zero. `false` for `user_wallet` and `child_balance`, **`true` for every system account** (they are sources or sinks). |
| `frozen` | boolean | Blocks **both** debits and credits. Set on a child's own `user_wallet` while they are a linked child (FR-008) and cleared at unlink. |
| `createdAt` / `updatedAt` | Date | Timestamps. |

Indexes:

- unique `(kind, ownerUserId)` where `ownerUserId` exists: one `user_wallet` and one `child_balance` per user. A re-linked child reuses the same `child_balance`.
- unique `systemCode` where it exists: one document per system account.

System accounts:

| `systemCode` | Used by | Typical sign of its balance |
|---|---|---|
| `card_settlement` | purchases, refunds, reversals, clearing adjustments | Positive: money children spent that is owed onward to the issuer. |
| `simulation_funding` | dev top-up (`/dev/wallet/simulate/top-up`) | Negative: play money handed out. |
| `fuel_migration` | the Ciro Fuel wallet migration script | Negative: legacy balances brought into the ledger. |

### 2.2 `LedgerEntry`: collection `ledger_entries`
File: `wallet/schemas/ledger-entry.schema.ts`

One immutable row per movement. Timestamps: `createdAt` only.

| Prop | Type | Responsibility |
|---|---|---|
| `idempotencyKey` | string, **unique** | Identity of the movement. Same key = same movement; a second post returns the first entry. Formats per type are in the table below. |
| `type` | `EntryType` | Why the money moved. Drives how the entry is shown in the activity feed and counted in the monthly summary. |
| `amountHalalas` | positive safe integer | How much. Always > 0; direction comes from debit/credit. |
| `currency` | `'SAR'` | As above. |
| `debitAccountId` | `ObjectId → LedgerAccount` | The account money **leaves** (its balance goes down). |
| `creditAccountId` | `ObjectId → LedgerAccount` | The account money **enters**. Must differ from the debit account. |
| `initiator` | `{ kind, userId? }` | Who caused it. `kind` = `parent`, `child`, `system` (scheduler, issuer) or `simulation` (dev tools). `userId` is set when a person acted. |
| `refs` | `{ linkId?, requestId?, payoutId?, cardTransactionId?, reversesEntryId? }` | Pointers to the business record behind the entry. `linkId` is on almost every entry and powers the per-link index. `reversesEntryId` is in the schema but **no current flow sets it**. |
| `riyadhDate` | `YYYY-MM-DD` | The Ciro day (Asia/Riyadh) the movement belongs to. Defaults to today in Riyadh. Used for daily and monthly windows, so a purchase at 23:30 Cairo time counts for the right Riyadh day. |
| `createdAt` | Date | Insert time; sort key for feeds and cursors. |

Indexes: unique `idempotencyKey`; `(debitAccountId, createdAt desc)`;
`(creditAccountId, createdAt desc)`; `(refs.linkId, createdAt desc)`.

**Immutability.** `pre` hooks for `updateOne`, `updateMany`, `findOneAndUpdate`,
`findOneAndReplace`, `findOneAndDelete`, `replaceOne`, `deleteOne` (query and
document) and `deleteMany` throw `LEDGER_IMMUTABLE_MESSAGE`; `save()` on a
non-new document throws too. The e2e suite checks each of them.

**Entry types** (debit → credit):

| `EntryType` | Debit → credit | Posted by | `idempotencyKey` | `refs` |
|---|---|---|---|---|
| `top_up` | parent `user_wallet` → `child_balance` | `AllowanceService.topUp` | `topup:{Idempotency-Key}` | `linkId` |
| `pull_back` | `child_balance` → parent `user_wallet` | `AllowanceService.pullBack` | `pullback:{Idempotency-Key}` | `linkId` |
| `allowance_payout` | parent `user_wallet` → `child_balance` | `PayoutsService.payOne` / `payNow` | `payout:{childId}:{YYYY-MM}` | `linkId` (+ `payoutId` on Pay now) |
| `request_approval` | parent `user_wallet` → `child_balance` | `AllowanceRequestsService.approve` | `request:{requestId}` | `linkId`, `requestId` |
| `purchase` | `child_balance` → `card_settlement` | `CardAuthorizationService.authorize` | `card:{provider}:{issuerTxnId}` | `linkId`, `cardTransactionId` |
| `refund` | `card_settlement` → `child_balance` (or the **former parent's** wallet after unlink) | `CardAuthorizationService.refund` | `card-refund:{provider}:{issuerTxnId}` | `linkId`, `cardTransactionId` |
| `purchase_reversal` | `card_settlement` → `child_balance` (or former parent) | `CardAuthorizationService.reverse` | `card-rev:{provider}:{issuerTxnId}` | `linkId`, `cardTransactionId` |
| `clearing_adjustment` | child → settlement if the final amount is **higher**; settlement → child if **lower** | `CardAuthorizationService.settle` | `card-clear:{provider}:{issuerTxnId}` | `linkId`, `cardTransactionId` (the original) |
| `unlink_return` | `child_balance` → parent `user_wallet` (whole balance) | `FamilyService.unlink` | `unlink:{linkId}` | `linkId` |
| `simulated_funding` | `simulation_funding` → user wallet | dev controller | `simfund:{Idempotency-Key}` | none |
| `migration_opening` | `fuel_migration` → user wallet | `src/scripts/migrate-fuel-wallets.ts` | `fuel-migration:{legacyWalletId}` | none |
| `correction` | any | **nothing posts it today**; reserved for manual fixes | n/a | n/a |

### 2.3 `ReconciliationReport`: collection `ledger_reconciliation_reports`
File: `wallet/schemas/reconciliation-report.schema.ts`

One document per reconciliation run (R15). Not append-only; a new run is a new document.

| Prop | Responsibility |
|---|---|
| `runAt` | When the run started. Indexed descending: the admin endpoint reads the latest runs. |
| `accountsChecked` | How many accounts the first pass compared. |
| `mismatches[]` | `{ accountId, cachedHalalas, derivedHalalas }` for every account still different after the second pass. |
| `counterRewrites[]` | `{ childUserId, riyadhDate, from, to }` for each Redis spend counter the `spend-counters` check corrected. |
| `checks[]` | `{ name, ok, details? }` for every extra check other modules registered. A thrown error is recorded as `ok: false`. |
| `status` | `'ok'` or `'mismatch'`. `'mismatch'` if any account differs or any extra check failed. |

### 2.4 Related schemas that point into the ledger

These are not part of `WalletModule`, but each one stores a ledger reference or
a figure the ledger flows depend on. Files are in `family-core/schemas/`.

| Collection | Money-related props | Role in the money flow |
|---|---|---|
| `family_links` | `childAccountId` → `LedgerAccount`; `status` (`active` / `unlinked`); `rev` | Ties parent and child to the child's ledger account. `rev` is bumped **in the same transaction** as every change to the child's summary; clients keep the highest `rev` and ignore older updates. Unique active link per child (FR-004). |
| `allowance_settings` | `monthlyAmountHalalas`, `payoutDay`, `dailyLimitHalalas`, `perPurchaseMaxHalalas`, `blockedCategories`, `payoutsActiveFromMonth` | Inputs to payouts and to the purchase decision. `payoutsActiveFromMonth` stops a payout for months before the amount was switched on (R14). |
| `allowance_payouts` | unique `(childUserId, month)`; `amountHalalas`; `status` (`paid`, `failed`, `paid_late`); `failureReason`; `ledgerEntryId` | One row per child per month. The unique index plus the ledger key make double payment impossible. |
| `allowance_requests` | `amountHalalas` (asked), `approvedAmountHalalas`, `status`, `ledgerEntryId`; unique pending request per child | A child's request for more money. Approval links the request to the `request_approval` entry. |
| `daily_limit_boosts` | unique `(childUserId, riyadhDate)`; `amountHalalas`; `requestIds[]` | Raises **today's** daily limit by the approved amount. Moves no money; older dates are ignored, which is the midnight reset. |
| `cards` | `status` (`active`, `paused`, `inactive`) | Read by the purchase decision. |
| `card_transactions` | unique `(provider, issuerTxnId)`; `kind` (`authorization`, `refund`, `reversal`); `outcome`; `declineReason`; `settlement`; `refundedHalalas`; `originalTransactionId`; `ledgerEntryId`; `riyadhDate`; `source` | The business record of each card event. Declines are stored here but **never** create a ledger entry (FR-043). `refundedHalalas` is capped at the original amount by a guarded `$inc`. `parentUserId` and `linkId` are copied at purchase time so a later refund credits the right parent. |

Redis keys (not a schema, but part of the money path):

| Key | Responsibility |
|---|---|
| `allowance:spent:{childId}:{riyadhDate}` | Spent-today counter, TTL 2 days. A cache of approved purchases minus same-day returns. Rebuilt from `card_transactions` when missing. |
| `allowance:comp:{cardTransactionId}` | Marker that makes a counter release idempotent. |

---

## 3. Services: what each one does and calls

```text
Controllers / jobs / issuer events
        │
        ▼
 AllowanceService · PayoutsService · AllowanceRequestsService
 CardAuthorizationService · FamilyService · migrate-fuel-wallets
        │  (only these calls)
        ▼
   WalletService ──► LedgerService ──► LedgerEntriesRepository
        │                │         └─► LedgerAccountsRepository
        │                └─► LedgerHealthService
        └─► LedgerAccountsRepository, LedgerHealthService
```

### 3.1 `LedgerHealthService`: `wallet/ledger-health.service.ts`
Decides whether money features may run.

| Member | Does |
|---|---|
| `onModuleInit()` / `ready()` | Runs the boot check once and caches the promise, so other modules' init hooks can await it. |
| `check()` | Runs `hello` on the connection; the ledger is available only if `setName` is a non-empty string (a replica set). If not, it logs `[LEDGER DISABLED]` and raises the ops alert `LEDGER_DISABLED`. Never throws. |
| `ledgerAvailable` | Boolean getter. `CardAuthorizationService` reads it to decline fast. |
| `assertAvailable()` | Throws `503 { error: 'LEDGER_UNAVAILABLE' }`. Called by `runInTransaction` and `GET /wallet/me`. |
| `setAvailable()` | Test and ops hook. |

Calls: `OpsAlertService.alert`.

### 3.2 Repositories
Both extend `common/repositories/base.repository.ts`.

**`LedgerAccountsRepository`** (`wallet/repositories/ledger-accounts.repository.ts`)

| Method | Does |
|---|---|
| `findById`, `findByIds`, `findOwned(kind, owner)` | Reads; all accept an optional session so they see the transaction's snapshot. String ids are converted to `ObjectId` (Mongoose does **not** cast strings in filters here). |
| `upsertOwned(kind, owner)` | Creates the account with `$setOnInsert` if missing; safe under concurrent callers (retries a duplicate-key race outside a session). |
| `upsertSystem(code)` | Same, for a system account, with `allowNegative: true`. |
| `debit(id, amount, allowNegative, session)` | Guarded `updateOne`: filter `{ _id, frozen: false }` plus `balanceHalalas >= amount` unless `allowNegative`, then `$inc: -amount`. Returns `false` if the guard did not match. |
| `credit(id, amount, session)` | Guarded `updateOne` on `{ _id, frozen: false }`, `$inc: +amount`. |
| `setFrozen(id, frozen, session?)` | Sets the flag. |
| `allCursor()` | Streams every account for reconciliation. |

**`LedgerEntriesRepository`** (`wallet/repositories/ledger-entries.repository.ts`)

| Method | Does |
|---|---|
| `insert(entry, session)` | Creates the entry inside the transaction (currency defaults to SAR). |
| `findByIdempotencyKey(key, session?)` | The replay check. |
| `findById` | Read by id. |
| `findForAccount(accountId, opts)` | Entries touching the account on either side, newest first. Options: `types`, `since`, `fromDate`/`toDate` (on `riyadhDate`), `before` (cursor on `createdAt` + `_id`), `limit`. Used by summaries and the activity feed. |
| `derivedBalances(ids?)` | Two aggregations (sum of credits, sum of debits per account) merged into `accountId → Σcredits − Σdebits`. Used by reconciliation and the invariant tests. |

### 3.3 `LedgerService`: `wallet/ledger.service.ts`
The only code that changes balances.

**`runInTransaction(fn)`**
1. `health.assertAvailable()`.
2. Starts a session and runs `fn(session)` inside `session.withTransaction`.
3. `withTransaction` **retries** transient errors (for example write conflicts between concurrent movements on the same account), so `fn` may run more than once. It must write only through `session` and have no side effects outside the database. Socket events and pushes go **after** it resolves.
4. If the transaction fails with a duplicate-key error on `idempotencyKey` (another request committed the same key first), it retries up to 3 attempts; the second attempt then finds the existing entry and replays it.
5. Always ends the session.

**`post(input, session)`**
1. Validates: `amountHalalas` is a positive safe integer and the two accounts differ, else `LedgerInvariantError`.
2. **Replay check:** looks up `idempotencyKey` inside the session; if found, returns `{ entry, replayed: true }` and writes nothing.
3. Loads both accounts in the session. Missing → `LedgerInvariantError`. Either `frozen` → `AccountFrozenError`.
4. Inserts the `LedgerEntry`.
5. `accounts.debit(...)` (guarded). `false` → `InsufficientBalanceError`.
6. `accounts.credit(...)`. `false` → `AccountFrozenError`.
7. Returns `{ entry, replayed: false }`.

Any error aborts the whole transaction, so the entry insert from step 4 rolls
back with it. Two concurrent debits on one account serialize on the guarded
`$inc`: the second one that no longer fits gets `InsufficientBalanceError`.

### 3.4 `WalletService`: `wallet/wallet.service.ts`
The public API for every other module.

| Method | Does | Calls |
|---|---|---|
| `onModuleInit()` | Creates the three system accounts **outside any transaction** (an account created inside a transaction's snapshot window would be invisible to it). Skipped if the ledger is unavailable. | `health.ready`, `getSystemAccount` |
| `getOrCreateUserWallet(userId, session?)` | The user's `user_wallet`, created on first use. | `accounts.upsertOwned` |
| `findUserWallet(userId, session?)` | Same, read only. | `accounts.findOwned` |
| `createChildAccount(childId, session)` | The child's `child_balance`, created or reused. Unfreezes it if a previous link left it frozen. | `accounts.upsertOwned`, `setFrozen` |
| `findChildAccount(childId, session?)` | Read only. | `accounts.findOwned` |
| `getSystemAccount(code)` | Account id of a system account, created if needed and cached in a map. | `accounts.upsertSystem` |
| `getAccount`, `getBalance(id, session?)` | Reads one account or just its cached `balanceHalalas` (0 if missing). | `accounts.findById` |
| `setFrozen(id, frozen, session)` | Freeze or unfreeze. | `accounts.setFrozen` |
| `transfer(input, session)` | Renames `from`/`to` to debit/credit and posts one entry. Input: `type`, `fromAccountId`, `toAccountId`, `amountHalalas`, `idempotencyKey`, `initiator`, `refs?`, `riyadhDate?`. | `ledger.post` |
| `runInTransaction(fn)` | Passthrough. | `ledger.runInTransaction` |

### 3.5 Reconciliation: `wallet/reconciliation.*.ts`

**`ReconciliationService`**

| Method | Does |
|---|---|
| `registerCheck(name, fn)` | Other modules add a check whose result goes into the same report. `FamilyCoreModule` registers `spend-counters`, which calls `SpendCounterService.reconcileDay(today)` and rewrites drifted Redis counters. |
| `run()` | 1) Compares every account's cached balance to `derivedBalances()`. 2) If any differ, waits **750 ms** and re-compares only those accounts, so an in-flight transfer cannot raise a false alarm. 3) Runs the registered checks (an exception becomes `ok: false`). 4) Saves a `ReconciliationReport`. 5) On `status: 'mismatch'`, raises **one** `LEDGER_MISMATCH` ops alert with the report id, mismatch count and failed check names. A clean run raises none. |
| `latest(limit)` | Last N reports (1 to 100). |

**`ReconciliationProcessor`** (queue `ledger-maintenance`): on module init it registers the job scheduler `ledger-reconciliation` with cron `0 3 * * *` in `Asia/Riyadh`, and `process()` calls `run()`. It has its own queue so the shared wallet's check never depends on the allowance module.

**`ReconciliationController`**: `GET /admin/ledger/reconciliation?limit=` guarded by `AdminKeyGuard` **only** (the one endpoint without a JWT guard, so no user token can reach it).

### 3.6 Wallet controllers

| Route | Guards | Does |
|---|---|---|
| `GET /wallet/me` (`WalletController`) | `JwtAuthGuard` | `health.assertAvailable()`, then `getOrCreateUserWallet`. Returns `{ accountId, balanceHalalas, currency: 'SAR', frozen }`. The Flutter app calls it for the real wallet balance (FR-026). |
| `GET /admin/ledger/reconciliation` | `AdminKeyGuard` | Reports, see above. |
| `POST /dev/wallet/simulate/top-up` | `JwtAuthGuard`, `NonProductionGuard`, `AdminKeyGuard` + `Idempotency-Key` | Dev only (module not registered in production). Posts `simulated_funding` from `simulation_funding` into the caller's wallet in one transaction and returns `{ entryId, balanceHalalas }`. A frozen wallet (the caller is a linked child) answers `409 ACCOUNT_FROZEN`. |
| `POST /dev/wallet/reconciliation/run` | same | Runs `ReconciliationService.run()` immediately. |

`Idempotency-Key` must be a UUID v4 (`common/decorators/idempotency-key.decorator.ts`), else `400 IDEMPOTENCY_KEY_REQUIRED`.

### 3.7 Domain errors: `wallet/ledger.errors.ts`

| Error | Raised when | Mapped by callers to |
|---|---|---|
| `InsufficientBalanceError` | Guarded debit did not match | `INSUFFICIENT_FUNDS` (top-up, approve, Pay now), `AMOUNT_EXCEEDS_CHILD_BALANCE` (pull-back), a **failed payout row** (monthly payout), a decline `INSUFFICIENT_BALANCE` (card purchase) |
| `AccountFrozenError` | Either account is frozen | `409 ACCOUNT_FROZEN` in the dev top-up |
| `LedgerInvariantError` | Programming error: bad amount, same account twice, missing account | Not mapped; surfaces as a 500 |
| `isDuplicateKeyError(err, field?)` | Mongo error 11000, optionally for one field | Used for retries and "someone else won" handling |

### 3.8 Callers: who posts what

| Module and method | Wallet calls | Entry type |
|---|---|---|
| `family/family.service.ts` `confirm` | `runInTransaction`, `createChildAccount`, `getOrCreateUserWallet`, `setFrozen(true)` | none (account setup) |
| `family/family.service.ts` `unlinkLink` | `runInTransaction`, `getBalance`, `getOrCreateUserWallet`, `transfer`, `findUserWallet`, `setFrozen(false)` | `unlink_return` |
| `allowance/allowance.service.ts` `moveMoney` | `runInTransaction`, `getOrCreateUserWallet`, `transfer`, `getBalance` | `top_up`, `pull_back` |
| `allowance/payouts.service.ts` `payOne`, `payNow` | `runInTransaction`, `getOrCreateUserWallet`, `transfer` | `allowance_payout` |
| `allowance-requests/allowance-requests.service.ts` `approve` | `runInTransaction`, `getOrCreateUserWallet`, `transfer` | `request_approval` |
| `cards/card-authorization.service.ts` `authorize` | `getBalance`, `runInTransaction`, `getSystemAccount('card_settlement')`, `transfer` | `purchase` |
| `cards/card-authorization.service.ts` `returnMoney` (refund, reversal) | `runInTransaction`, `getSystemAccount`, `getOrCreateUserWallet`, `transfer` | `refund`, `purchase_reversal` |
| `cards/card-authorization.service.ts` `settle` | `runInTransaction`, `getSystemAccount`, `transfer` | `clearing_adjustment` |
| `family-core/child-summary.service.ts` | `getBalance`; reads entries with `findForAccount` | read only |
| `allowance/activity-feed.service.ts` | reads entries | read only |
| `src/scripts/migrate-fuel-wallets.ts` | `getSystemAccount('fuel_migration')`, `runInTransaction`, `getOrCreateUserWallet`, `transfer` | `migration_opening` |

Other transactional flows (create, cancel, decline and expire a request; pause
and resume a card) use `runInTransaction` only so a status change and the
`rev` bump commit together. They post no entry.

---

## 4. Workflows, step by step

### 4.1 Boot
1. `LedgerHealthService.onModuleInit` runs `hello`. Replica set → available; otherwise money routes return `503 LEDGER_UNAVAILABLE`, card authorizations decline with `SERVICE_UNAVAILABLE`, payout jobs fail so they retry. Chat keeps working.
2. `WalletService.onModuleInit` creates the three system accounts.
3. `ReconciliationProcessor` registers the 03:00 Riyadh nightly job. `AllowanceSchedulerProcessor` registers its own jobs: payout fan-out at 06:00, reminders at 18:00, and a request-expiry sweep every 10 minutes (all Riyadh time).

### 4.2 Getting money into a parent wallet
Today there are two sources, both with a system account on the other side:
- **Dev:** `POST /dev/wallet/simulate/top-up` (section 3.6).
- **Legacy Fuel balances:** `migrate-fuel-wallets.ts` (section 4.12).

No payment-gateway top-up exists yet. Nothing in `ciro-fuel` calls the ledger.

### 4.3 Linking a child (`FamilyService.confirm`)
After the child claims a code and the parent confirms, one transaction:
1. Checks roles and limits (a child cannot be a parent, one active parent per child, max children per parent).
2. `createChildAccount` creates or reuses the child's `child_balance`.
3. Inserts the `family_links` row (`childAccountId`, `rev: 1`), the default `allowance_settings`, and the card.
4. `getOrCreateUserWallet(child)` then `setFrozen(true)`: the child's own wallet takes no movements while linked (FR-008).

No money moves yet.

### 4.4 Parent top-up and pull-back (`AllowanceService.moveMoney`)
`POST /allowance/children/:childId/top-ups` and `…/pull-backs`, each with an `Idempotency-Key`.
1. `assertParentOf(actor, child)` returns the active link.
2. One transaction: `getOrCreateUserWallet(parent)`; `transfer` parent → child (`top_up`) or child → parent (`pull_back`) with key `topup:{key}` / `pullback:{key}` and `refs.linkId`; if **not replayed**, `links.bumpRev`.
3. `InsufficientBalanceError` becomes `INSUFFICIENT_FUNDS` (top-up) or `AMOUNT_EXCEEDS_CHILD_BALANCE` (pull-back).
4. After commit and only if not replayed: `events.summaryChanged` and `events.notify`.
5. Returns `{ entryId, parentBalanceHalalas, summary }`.

### 4.5 Monthly allowance payout (`PayoutsService`)
- The 06:00 Riyadh job `payout-fanout` calls `PayoutsService.findDue`: children with a monthly amount > 0, `payoutsActiveFromMonth` reached, the payout date reached and no payout row for the month. It enqueues one `payout` job per child with job id `payout-{childId}-{month}` (so the same child and month cannot be queued twice), several attempts and exponential backoff starting at 2 minutes. The job calls `payOne`.
- If the **last** attempt fails, `AllowanceSchedulerProcessor.handleFailure` calls `markSystemFailed` and raises the ops alert `PAYOUT_SYSTEM_FAILURE`.
- The 18:00 `payout-reminders` job (`runReminders`, FR-033) looks at tomorrow's payouts and sends a parent one reminder per day (a Redis `SET NX` guard) when their wallet balance (`findUserWallet`) is below the total due. It moves no money.
- `payOne(childId, month)`, one transaction: `transfer` parent → `child_balance`, type `allowance_payout`, key `payout:{childId}:{month}`, initiator `system`; insert the `allowance_payouts` row (`paid`, `ledgerEntryId`); `bumpRev`.
- **Not enough funds** is a business outcome, not an error: it writes a `failed` payout row (`INSUFFICIENT_FUNDS`), bumps `rev`, tells the parent, and is **not** retried automatically (FR-032). Any other error is rethrown so the job retries.
- A duplicate key (row or ledger key already exists) returns `skipped`.
- If the ledger is down for the final retry, `markSystemFailed` writes a `failed` row with `SERVICE_UNAVAILABLE` using plain writes (the ledger may be what is down).
- **Pay now** (`payNow`, `POST …/payouts/:payoutId/pay`): same entry **with the same key**, so a race with the scheduler cannot pay twice. Allowed until the next payout date. Marks the row `paid_late`.
- After commit (`afterPaid`): `events.summaryChanged`, then one `allowance.payoutPaid` notification to the child and one to the parent. A failed payout instead sends the parent `allowance.payoutFailed`.

### 4.6 Child request for more money (`AllowanceRequestsService.approve`)
Creating, cancelling, declining or expiring a request moves no money. **Approve** (full or partial, `0 < approved <= requested`):
1. One transaction: `transfer` parent → child, type `request_approval`, key `request:{requestId}`.
2. `requests.transition` is `findOneAndUpdate({ _id, status: 'pending' })`. If another answer won, it throws and the **ledger entry rolls back**.
3. `boosts.addBoost` raises today's daily limit by the approved amount.
4. `bumpRev`.
5. After commit: `events.requestResolved`, `summaryChanged`, `notify`.

### 4.7 Card purchase (`CardAuthorizationService.authorize`)

```mermaid
sequenceDiagram
  participant I as Issuer / dev simulator
  participant A as CardAuthorizationService
  participant R as Redis spend counter
  participant W as WalletService / LedgerService
  participant M as MongoDB (transaction)
  I->>A: authorization_request (issuerTxnId, amount, category)
  A->>A: replay check on (provider, issuerTxnId)
  A->>A: ledger available? else decline SERVICE_UNAVAILABLE
  A->>W: 1 snapshot: getBalance(child account)
  A->>A: 2 decideAuthorization (pure)
  A->>R: 3 reserve (Lua: check + INCRBY)
  A->>W: 4 runInTransaction
  W->>M: insert card_transactions row
  W->>M: post purchase entry (child → card_settlement)
  W->>M: bumpRev
  M-->>A: commit
  A-->>I: approved
  A->>A: 5 after commit: summaryChanged, parent notification
```

1. **Snapshot.** Load card link and settings, today's boost, the child's cached balance and the Redis spent-today counter.
2. **Pure decision** (`cards/authorization/decide-authorization.ts`, no I/O). First failing rule wins: `CARD_INACTIVE`, `CARD_PAUSED`, `BLOCKED_CATEGORY` (always-blocked categories included), `OVER_PER_PURCHASE_LIMIT`, `OVER_DAILY_LIMIT`, `INSUFFICIENT_BALANCE`. A decline writes a `card_transactions` row and **no ledger entry**.
3. **Reservation.** A Lua script atomically checks `spent + amount <= effective limit` and increments. On a missing key it rebuilds the counter from `card_transactions` and retries. Over the limit → `OVER_DAILY_LIMIT`.
4. **One Mongo transaction:** insert the `card_transactions` row (`authorized`), `transfer` child → `card_settlement` (type `purchase`, key `card:{provider}:{issuerTxnId}`), link the entry id on the row, `bumpRev`. If the guarded debit fails the transaction aborts, the counter reservation is released, and the outcome is `INSUFFICIENT_BALANCE`.
5. **After commit:** `events.summaryChanged` (emits `allowanceUpdated` to the child and parent, which is what the watch refresh follows) and the parent purchase notification.

**Fail closed.** The whole path runs against a **1,500 ms** budget. A timeout, an exception or an unavailable ledger records a decline `SERVICE_UNAVAILABLE`, releases the reservation and moves no money. If the inner flow finishes after the timeout, the unique `(provider, issuerTxnId)` insert decides which outcome stands. A replayed issuer event returns the stored outcome.

### 4.8 Refund, reversal and clearing
**Refund / reversal** (`refund`, `reverse` → `returnMoney`), one transaction:
1. Insert a `card_transactions` row (`refund` or `reversal`) pointing at the original via `originalTransactionId`.
2. `incRefunded(original, amount)`, a guarded `$inc` that refuses to pass the original amount (`refundExceedsRemaining`).
3. Destination: the child's `child_balance`, **or the former parent's `user_wallet` when the original link is no longer active** (FR-044).
4. `transfer` `card_settlement` → destination, type `refund` or `purchase_reversal`, key `card-refund:…` / `card-rev:…`.
5. Reversal also marks the original `settlement: 'reversed'`. If credited to the child, `bumpRev`.
6. After commit: a same-day return releases the same amount from today's spend counter (idempotent through `allowance:comp:*`), then `summaryChanged`.

**Clearing** (`settle`), one transaction: mark the original `settled`. If the final amount differs, post one `clearing_adjustment` for the difference (child → settlement if higher, settlement → child if lower), then `bumpRev`.

### 4.9 Unlinking (`FamilyService.unlinkLink`)
One transaction:
1. `markUnlinked` (terminal); another unlink winning throws `childNotFound`.
2. If the child's cached balance > 0: `transfer` child → parent `user_wallet`, type `unlink_return`, key `unlink:{linkId}`, for the **whole** balance.
3. Cancel a pending request, set the card `inactive`, and **unfreeze** the child's own `user_wallet`.

After commit: queue the issuer `terminate` sync, emit `unlinked`, notify. A re-link later reuses the same `child_balance`, which starts again from 0.

### 4.10 How balances and summaries are read
Clients never read raw accounts; they read `ChildSummaryService` (`family-core/child-summary.service.ts`, also pushed over the socket with each change). Formulas live in `family-core/allowance-math.ts` and are pure functions over integer halalas:

| Figure | Definition |
|---|---|
| `balanceHalalas` | `WalletService.getBalance(link.childAccountId)`: the cached account balance. |
| `spentTodayHalalas` | Redis counter for today's Riyadh date. |
| `effectiveDailyLimitHalalas` | `dailyLimit + max(0, todaysBoost)` |
| `availableTodayHalalas` | `max(0, min(effectiveLimit − spentToday, balance))` |
| `allowancePaidThisMonthHalalas` / `spentThisMonthHalalas` | `windowTotals` over the child's entries in the current allowance window: `allowance_payout` credits add to *paid*; `purchase` adds to *spent*; `refund` and `purchase_reversal` into the child subtract; `clearing_adjustment` adds or subtracts by direction. |
| `leftThisMonthHalalas` | `max(0, paid − spent)`, and 0 when nothing was paid. |
| `nextDay.availableTodayHalalas` | `min(dailyLimit, balance)` at the next Riyadh midnight (the complication's projection). |
| `rev` | `family_links.rev`: a monotonic counter bumped in the same transaction as each change. |

`ActivityFeedService` and `family-core/activity-mapper.ts` turn entries into feed items: `allowance_payout`, `top_up` and `request_approval` show as money in, `pull_back` and `unlink_return` as money out; purchases and refunds are mapped from `card_transactions`.

### 4.11 Nightly reconciliation
03:00 Asia/Riyadh: compare every `balanceHalalas` with Σcredits − Σdebits, re-check differences after 750 ms, run `spend-counters`, save a `ReconciliationReport`, raise one `LEDGER_MISMATCH` alert on any difference. A drifted Redis counter is **rewritten** from `card_transactions` and listed in `counterRewrites`; it does not by itself make the status `mismatch`.

Alerts always log `[OPS ALERT] <code>` and, when `OPS_ALERT_WEBHOOK_URL` is set, POST `{ code, message, details, at }` there. They never throw.

### 4.12 Migrating legacy Fuel wallets (`src/scripts/migrate-fuel-wallets.ts`)
Run with exactly one mode: `--dry-run` (count and total, abort on a non-integer balance), `--apply` (one `migration_opening` entry per wallet with a positive balance, key `fuel-migration:{walletId}`, re-runnable because the key is unique), `--verify` (compare ledger and legacy data, write a JSON report, exit 1 on any difference), `--retire-legacy` (rename `wallets` to `legacy_fuel_wallets_<YYYYMMDD>`, only after a passing verify). **Before `--apply`, the Fuel team must confirm legacy balances are in halalas.**

---

## 5. Error and failure map

| Situation | Where it is detected | Result |
|---|---|---|
| MongoDB is not a replica set | `LedgerHealthService.check` | `503 LEDGER_UNAVAILABLE` on money routes; purchases decline `SERVICE_UNAVAILABLE`; payout jobs retry, then a `failed` row with `SERVICE_UNAVAILABLE`; ops alert `LEDGER_DISABLED` |
| Not enough balance | guarded debit in `LedgerAccountsRepository.debit` | the transaction aborts; the caller's mapped code (section 3.7) |
| Frozen account | `LedgerService.post` | `AccountFrozenError` |
| Same request sent twice | unique `idempotencyKey` | the original entry is returned, nothing is written, no events or pushes are sent again |
| Two parents' answers race on a request | `requests.transition` on `status: 'pending'` | one wins; the loser's ledger entry rolls back, error `REQUEST_ALREADY_RESOLVED` |
| Purchase takes longer than 1,500 ms | `CardAuthorizationService` budget | decline `SERVICE_UNAVAILABLE`, no money moved |
| Cached balance differs from the ledger | nightly reconciliation | `ReconciliationReport.status = 'mismatch'`, one `LEDGER_MISMATCH` alert |
| Missing or non-UUID `Idempotency-Key` | `IdempotencyKey` decorator | `400 IDEMPOTENCY_KEY_REQUIRED` |

---

## 6. Rules for adding a new money flow

1. **Add an `EntryType`** and decide its debit → credit direction and its idempotency key. The key must be derived from something that is unique to the business event, never random per attempt.
2. **Call only `WalletService`.** Never touch `ledger_accounts` or `ledger_entries` from another module.
3. **Do everything that must be atomic in one `runInTransaction`**: the entry, your own business row, and `links.bumpRev` if the child's summary changes. Write only through the session.
4. **Keep side effects out of the transaction.** It can run more than once. Socket events, pushes, queue jobs and Redis writes go after it resolves.
5. **Skip the after-commit work when `replayed` is true**, so a retried request does not notify twice.
6. **Map `InsufficientBalanceError` and `AccountFrozenError` to your own API error codes.** Do not let them leak.
7. **Pass `ObjectId`s, not strings,** in Mongoose filters (strings are not cast on these schemas).
8. **Choose accounts correctly:** a person's money is a `user_wallet`, a linked child's spendable money is a `child_balance`, anything crossing the app boundary goes through a system account.
9. **Extend the tests:** the ledger-invariant e2e (`test/ledger-invariants.e2e-spec.ts`) checks that cached balances equal Σcredits − Σdebits under random concurrent transfers, that replays create no entry and that the immutability hooks throw.

---

## 7. File index

| Area | Files (under `chat-app-backend/src/modules/`) |
|---|---|
| Wallet schemas | `wallet/schemas/ledger-account.schema.ts`, `ledger-entry.schema.ts`, `reconciliation-report.schema.ts` |
| Wallet repositories | `wallet/repositories/ledger-accounts.repository.ts`, `ledger-entries.repository.ts` |
| Wallet services | `wallet/ledger.service.ts`, `wallet.service.ts`, `ledger-health.service.ts`, `reconciliation.service.ts`, `reconciliation.processor.ts` |
| Wallet HTTP | `wallet/wallet.controller.ts`, `wallet/reconciliation.controller.ts`, `wallet/dev/wallet-dev.controller.ts`, `wallet/dev/simulate-top-up.dto.ts` |
| Wallet errors and wiring | `wallet/ledger.errors.ts`, `wallet/wallet.module.ts` |
| Flows that use the wallet | `family/family.service.ts`, `allowance/allowance.service.ts`, `allowance/payouts.service.ts`, `allowance-requests/allowance-requests.service.ts`, `cards/card-authorization.service.ts`, `cards/authorization/decide-authorization.ts` |
| Read models | `family-core/child-summary.service.ts`, `family-core/allowance-math.ts`, `family-core/activity-mapper.ts`, `allowance/activity-feed.service.ts`, `family-core/spend-counter.service.ts` |
| Related schemas | `family-core/schemas/family-link`, `allowance-settings`, `allowance-payout`, `allowance-request`, `daily-limit-boost`, `card`, `card-transaction` |
| Shared helpers | `common/decorators/idempotency-key.decorator.ts`, `common/ops-alert/ops-alert.service.ts`, `common/utils/riyadh-time.util.ts`, `common/guards/admin-key.guard.ts` |
| Scripts | `src/scripts/migrate-fuel-wallets.ts` |
