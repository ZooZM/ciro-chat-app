# Data Model: Kids Allowance with Apple Watch Companion (026)

**Plan**: [plan.md](plan.md) | **Research**: [research.md](research.md)

All money is an integer number of **halalas** (1 SAR = 100 halalas). Field names end in `Halalas`. Every money-bearing API object also carries `currency: "SAR"`. "Riyadh date" means `YYYY-MM-DD` in Asia/Riyadh.

---

## 1. Backend: MongoDB collections (`../chat-app-backend`)

MongoDB runs as a single-node replica set (research R2). Every write that moves money, or changes what a summary shows, happens inside one transaction that also increments `family_links.rev`.

### 1.1 `ledger_accounts`: module `wallet`

| Field | Type | Rules |
|---|---|---|
| `_id` | ObjectId | |
| `kind` | `'user_wallet' \| 'child_balance' \| 'system'` | |
| `ownerUserId` | ObjectId → User | required unless `kind = system` |
| `systemCode` | `'card_settlement' \| 'simulation_funding' \| 'fuel_migration'` | required iff `kind = system` |
| `currency` | `'SAR'` | |
| `balanceHalalas` | safe int | cache of Σcredits − Σdebits; ≥ 0 unless `allowNegative` |
| `allowNegative` | bool | `true` only for system accounts |
| `frozen` | bool | default `false`; `true` for a linked child's own `user_wallet` (FR-008) |
| `createdAt`, `updatedAt` | Date | |

Indexes:
- unique `{ kind: 1, ownerUserId: 1 }` (partial: `ownerUserId` exists)
- unique `{ systemCode: 1 }` (partial: `systemCode` exists)

**Invariant (FR-022)**: `balanceHalalas == Σ(entries where creditAccountId = _id) − Σ(entries where debitAccountId = _id)`. It is checked nightly (R15) and in jest invariant tests.

### 1.2 `ledger_entries`: module `wallet` (append-only)

| Field | Type | Rules |
|---|---|---|
| `_id` | ObjectId | |
| `idempotencyKey` | string | **unique**; see key formats below |
| `type` | enum `EntryType` | see table below |
| `amountHalalas` | safe int | `> 0` |
| `currency` | `'SAR'` | |
| `debitAccountId` | ObjectId → ledger_accounts | money leaves |
| `creditAccountId` | ObjectId → ledger_accounts | money arrives; `≠ debitAccountId` |
| `initiator` | `{ kind: 'parent' \| 'child' \| 'system' \| 'simulation', userId?: ObjectId }` | FR-021 "who started it" |
| `refs` | `{ linkId?, requestId?, payoutId?, cardTransactionId?, reversesEntryId? }` | FR-021 "link to related request or purchase" |
| `riyadhDate` | string | day bucket for spent-today / month window queries |
| `createdAt` | Date | the only timestamp; there is no `updatedAt` |

Indexes:
- unique `{ idempotencyKey: 1 }`
- `{ debitAccountId: 1, createdAt: -1 }`
- `{ creditAccountId: 1, createdAt: -1 }`
- `{ 'refs.linkId': 1, createdAt: -1 }`

**Immutability (FR-021)**: schema middleware throws on `updateOne`, `updateMany`, `findOneAndUpdate`, `replaceOne`, `deleteOne` and `deleteMany`. Corrections are new entries of type `correction` with `refs.reversesEntryId`.

`EntryType`, what it moves, and its idempotency key:

| `type` | Debit → Credit | `idempotencyKey` |
|---|---|---|
| `allowance_payout` | parent `user_wallet` → `child_balance` | `payout:{childUserId}:{YYYY-MM}` |
| `top_up` | parent `user_wallet` → `child_balance` | `topup:{clientRequestId}` (from `Idempotency-Key` header) |
| `pull_back` | `child_balance` → parent `user_wallet` | `pullback:{clientRequestId}` |
| `request_approval` | parent `user_wallet` → `child_balance` | `request:{requestId}` |
| `purchase` | `child_balance` → `system:card_settlement` | `card:{provider}:{issuerTxnId}` |
| `clearing_adjustment` | either direction | `card-clear:{provider}:{issuerTxnId}` |
| `purchase_reversal` | `system:card_settlement` → `child_balance` | `card-rev:{provider}:{issuerTxnId}` |
| `refund` | `system:card_settlement` → `child_balance` (or → former parent `user_wallet` after unlink) | `card-refund:{provider}:{issuerTxnId}` |
| `unlink_return` | `child_balance` → parent `user_wallet` | `unlink:{linkId}` |
| `simulated_funding` | `system:simulation_funding` → `user_wallet` | `simfund:{clientRequestId}` |
| `migration_opening` | `system:fuel_migration` → `user_wallet` | `fuel-migration:{legacyWalletId}` |
| `correction` | either | `correction:{uuid}` |

### 1.3 `family_links`: module `family`

| Field | Type | Rules |
|---|---|---|
| `_id` | ObjectId | |
| `parentUserId` | ObjectId → User | |
| `childUserId` | ObjectId → User | `≠ parentUserId` |
| `status` | `'active' \| 'unlinked'` | |
| `childConfirmedAt`, `parentConfirmedAt` | Date | both set when the link is created (FR-003) |
| `childAccountId` | ObjectId → ledger_accounts | the child's `child_balance` account |
| `unlinkedAt` | Date? | |
| `unlinkReason` | `'parent' \| 'child_account_deleted'`? | |
| `rev` | int | `$inc` in every transaction that changes the child's summary; clients keep the highest |
| `createdAt`, `updatedAt` | Date | |

Indexes:
- unique `{ childUserId: 1 }` (partial: `status: 'active'`), which enforces at most one parent (FR-004)
- `{ parentUserId: 1, status: 1 }`

**Role rules (FR-004/005)**, checked inside the creating transaction:
- the child has no active link as a child and no active links as a parent
- the parent has no active link as a child
- the parent has fewer than 10 active children

**State**: `active → unlinked` (terminal; relinking creates a new document).

### 1.4 `allowance_settings`: module `allowance`

| Field | Type | Rules (FR-010–013) |
|---|---|---|
| `linkId` | ObjectId → family_links | unique |
| `childUserId`, `parentUserId` | ObjectId | denormalized for queries |
| `monthlyAmountHalalas` | int | `≥ 0`, `≤ ALLOWANCE_MAX_AMOUNT_HALALAS` |
| `payoutDay` | int | `1..31` |
| `dailyLimitHalalas` | int | `> 0` |
| `perPurchaseMaxHalalas` | int | `> 0` and `≤ dailyLimitHalalas` (US1-6) |
| `blockedCategories` | `SpendingCategory[]` | blockable categories only; always-blocked ones are implicit |
| `purchaseNotifications` | bool | default `true` (FR-013) |
| `payoutsActiveFromMonth` | `'YYYY-MM' \| null` | set each time `monthlyAmountHalalas` goes from 0 to > 0, on first set-up or when turned back on (R14) |
| `updatedBy`, `updatedAt` | | |

Defaults on link creation (product config, editable right after linking): monthly `0`, payout day `1`, daily `5000` (50.00), per-purchase `5000`, none blocked, notifications on.

`SpendingCategory`:
- blockable: `food_dining`, `groceries`, `transport`, `entertainment`, `gaming`, `shopping`, `online`, `education`, `health`
- always blocked: `gambling`, `alcohol_tobacco`, `adult` (FR-011)

### 1.5 `cards`: module `cards`

| Field | Type | Rules |
|---|---|---|
| `childUserId`, `linkId` | ObjectId | |
| `provider` | `'stub'` (later `'nymcard'`) | |
| `cardRef` | string | unique per provider |
| `last4` | string | |
| `status` | `'active' \| 'paused' \| 'inactive'` | |
| `statusChangedAt`, `statusChangedBy` | | |

Index: unique `{ provider: 1, cardRef: 1 }`; `{ childUserId: 1, status: 1 }`.

**State**: `active ⇄ paused` (parent, FR-059); `active | paused → inactive` (unlink; terminal).

### 1.6 `card_transactions`: module `cards` (purchase attempts, refunds, reversals)

| Field | Type | Rules |
|---|---|---|
| `provider`, `issuerTxnId` | string | unique pair (idempotent webhooks/simulation) |
| `kind` | `'authorization' \| 'refund' \| 'reversal'` | |
| `cardId`, `childUserId`, `parentUserId`, `linkId` | ObjectId | parent/link captured at the time, so refunds after unlink credit the right parent |
| `merchantName` | string | 1–80 chars |
| `category` | `SpendingCategory` | |
| `mcc` | string? | real issuers only |
| `amountHalalas` | int > 0 | |
| `outcome` | `'approved' \| 'declined'` | refunds/reversals are always `approved` or rejected with 4xx |
| `declineReason` | `DeclineReason?` | FR-043 |
| `settlement` | `'authorized' \| 'settled' \| 'reversed'` | authorization only |
| `refundedHalalas` | int | authorization only; `≤ amountHalalas`, guarded `$inc` (FR-044) |
| `originalTransactionId` | ObjectId? | refunds/reversals |
| `ledgerEntryId` | ObjectId? | approved only |
| `riyadhDate` | string | |
| `source` | `'simulation' \| 'issuer'` | |
| `createdAt` | Date | |

Indexes: unique `{ provider: 1, issuerTxnId: 1 }`; `{ childUserId: 1, createdAt: -1 }`.

`DeclineReason`: `CARD_INACTIVE`, `CARD_PAUSED`, `BLOCKED_CATEGORY`, `OVER_PER_PURCHASE_LIMIT`, `OVER_DAILY_LIMIT`, `INSUFFICIENT_BALANCE`, `SERVICE_UNAVAILABLE`.

Declined attempts are **not** money movements (FR-043). They have no `ledgerEntryId`.

### 1.7 `allowance_payouts`: module `allowance`

| Field | Type | Rules |
|---|---|---|
| `childUserId`, `parentUserId`, `linkId` | ObjectId | |
| `month` | `'YYYY-MM'` | calendar month (FR-034) |
| `scheduledFor` | Riyadh date | `effectivePayoutDate(month, payoutDay)` |
| `amountHalalas` | int | settings value at run time |
| `status` | `'paid' \| 'failed' \| 'paid_late'` | |
| `failureReason` | `'INSUFFICIENT_FUNDS' \| 'SERVICE_UNAVAILABLE'`? | system errors are retried first; `SERVICE_UNAVAILABLE` is stored only after the last same-morning retry fails (R14) |
| `ledgerEntryId` | ObjectId? | |
| `paidAt`, `failedAt` | Date? | |

Index: **unique `{ childUserId: 1, month: 1 }`**.

**State**: (none) → `paid` | `failed`; `failed → paid_late` via "Pay now" until the next payout date (FR-032). After that, the row stays `failed`.

### 1.8 `allowance_requests`: module `allowance-requests`

| Field | Type | Rules |
|---|---|---|
| `childUserId`, `parentUserId`, `linkId` | ObjectId | |
| `amountHalalas` | int | `1..ALLOWANCE_MAX_REQUEST_HALALAS` |
| `reason` | `'food' \| 'transport' \| 'school' \| 'other'` | FR-050 |
| `source` | `'phone' \| 'watch'` | |
| `status` | `RequestStatus` | |
| `approvedAmountHalalas` | int? | full or `0 < x < amount` (FR-054) |
| `parentNote` | string? | ≤ 140 chars |
| `expiresAt` | Date | `createdAt + 24h` (FR-052) |
| `resolvedAt`, `resolvedBy` | | |
| `ledgerEntryId` | ObjectId? | |
| `createdAt` | Date | |

Indexes:
- **unique `{ childUserId: 1 }` (partial: `status: 'pending'`)** enforces one pending request (FR-051)
- `{ parentUserId: 1, status: 1, createdAt: -1 }`
- `{ status: 1, expiresAt: 1 }`

```text
pending ──approve(full)──────▶ approved
pending ──approve(partial)───▶ partially_approved
pending ──decline────────────▶ declined
pending ──child cancels──────▶ cancelled
pending ──24h elapsed────────▶ expired
pending ──unlink─────────────▶ cancelled
(any terminal) ──any answer──▶ 409 REQUEST_ALREADY_RESOLVED  (FR-056)
```

Every transition is a `findOneAndUpdate({ _id, status: 'pending' }, …)`, so exactly one writer wins.

### 1.9 `daily_limit_boosts`: module `allowance-requests`

| Field | Type | Rules |
|---|---|---|
| `childUserId` | ObjectId | |
| `riyadhDate` | string | Ciro day of the **approval** (edge case "approval crosses midnight") |
| `amountHalalas` | int | `$inc` per approval |
| `requestIds` | ObjectId[] | |

Index: unique `{ childUserId: 1, riyadhDate: 1 }`.

`effectiveDailyLimit(today) = settings.dailyLimitHalalas + boost(today)`. Older documents are ignored (FR-045 reset).

### 1.10 `auth_sessions`: module `auth` (watch device session, R8)

| Field | Type | Rules |
|---|---|---|
| `userId` | ObjectId | |
| `deviceType` | `'watch'` | |
| `refreshTokenHash` | string | SHA-256 of the current refresh token |
| `status` | `'active' \| 'revoked'` | |
| `revokedReason` | `'replaced' \| 'logout' \| 'unlinked'`? | |
| `createdAt`, `lastRefreshedAt`, `revokedAt` | Date | |

Index: unique `{ userId: 1, deviceType: 1 }` (partial: `status: 'active'`).

### 1.11 `devicetokens` (existing, `notifications`): changes

- `platform` enum: `'fcm' | 'apns' | 'apns-watch'` (`apns` keeps its current meaning: FCM token from an iPhone; research F8).
- New optional `locale: 'ar' | 'en'` (default `'ar'`).
- Revoking a watch session (replace, logout, unlink) deletes that user's `apns-watch` rows (R8). On unlink, the final watch refresh push is sent before the rows are deleted.

### 1.12 `ledger_reconciliation_reports`: module `wallet`

`{ runAt, accountsChecked, mismatches: [{ accountId, cachedHalalas, derivedHalalas }], counterRewrites: [{ childUserId, riyadhDate, from, to }], status: 'ok' | 'mismatch' }`.

### 1.13 Legacy `wallets` (Ciro Fuel), to be retired

`{ ownerId (unique), balance (safe int ≥ 0), currency: 'SAR' }`. It is read only by the migration script (R16), then renamed to `legacy_fuel_wallets_<YYYYMMDD>`.

---

## 2. Backend: Redis keys

| Key | Value | TTL | Owner |
|---|---|---|---|
| `family:link:{code}` | JSON `{ parentUserId, state: 'issued' \| 'claimed', childUserId?, createdAt }` | 600 s | family (R17) |
| `allowance:spent:{childUserId}:{riyadhDate}` | int halalas | 48 h | cards (R3) |
| `allowance:comp:{cardTransactionId}` | `1` | 48 h | cards: idempotent counter release |
| `allowance:reminder:{parentUserId}:{riyadhDate}` | `1` | 48 h | allowance: one reminder per day |

---

## 3. Derived values (computed server-side, returned in summaries)

Pure functions in `src/modules/family-core/allowance-math.ts`, unit-tested:

| Value | Definition (spec "Definitions") |
|---|---|
| `spentTodayHalalas` | Redis counter for today, rebuilt from ledger on miss: Σ purchase − Σ same-day refunds/reversals of same-day purchases |
| `effectiveDailyLimitHalalas` | `dailyLimitHalalas + boost(today)` |
| `availableTodayHalalas` | `max(0, min(effective − spentToday, balance))` |
| `allowanceWindow` | `[effectivePayoutDate(this or previous month), next effectivePayoutDate)`; calendar month if no allowance |
| `allowancePaidThisWindowHalalas` | Σ `allowance_payout` entries with `riyadhDate` in the window |
| `spentThisMonthHalalas` | net purchases (purchases − refunds − reversals ± clearing adjustments) in the window |
| `leftThisMonthHalalas` | `max(0, allowancePaidThisWindow − spentThisMonth)`; 0 if nothing was paid |
| `nextDay` | `{ startsAt: nextRiyadhMidnightUtc, availableTodayHalalas: min(dailyLimitHalalas, balance) }` (complication reset, R9) |

---

## 4. Flutter: SQLite `ciro_allowance.db` (schema v1, `AllowanceLocalDataSource`)

| Table | Columns | Notes |
|---|---|---|
| `family_state` | `id INTEGER PK CHECK(id=1)`, `role TEXT` (`none`/`parent`/`child`), `parent_json TEXT`, `rev INTEGER`, `synced_at INTEGER` | single row; drives the wallet entry point (FR-076) |
| `parent_wallet` | `user_id TEXT PK`, `balance_halalas INTEGER`, `synced_at INTEGER` | FR-026 balance card |
| `children` | `child_user_id TEXT PK`, `name`, `phone`, `avatar_url`, `summary_json TEXT`, `rev INTEGER`, `synced_at INTEGER` | parent list + detail header |
| `child_self` | `id INTEGER PK CHECK(id=1)`, `child_user_id`, `summary_json`, `settings_json`, `rev`, `synced_at` | child's own view |
| `allowance_settings` | `child_user_id TEXT PK`, `settings_json TEXT`, `synced_at` | parent settings form |
| `allowance_transactions` | `id TEXT PK`, `child_user_id TEXT`, `kind TEXT`, `direction TEXT`, `amount_halalas INTEGER`, `merchant TEXT`, `category TEXT`, `decline_reason TEXT`, `request_id TEXT`, `note TEXT`, `created_at INTEGER` | index `(child_user_id, created_at DESC)`; `INSERT OR REPLACE` by server id (dedup) |
| `allowance_requests` | `id TEXT PK`, `child_user_id`, `parent_user_id`, `amount_halalas`, `reason`, `status`, `approved_amount_halalas`, `parent_note`, `source`, `created_at`, `expires_at`, `resolved_at` | index `(parent_user_id, status)` |

Rules:
- Writes from REST and socket go through `upsert*` methods that **ignore** a payload whose `rev` is lower than the stored one.
- Streams (`watchChildren()`, `watchChildSummary(id)`, `watchTransactions(id)`, `watchPendingRequests()`, `watchChildSelf()`, `watchParentWallet()`) feed Cubits.
- `clearAll()` (logout) deletes every row and emits empty values on every stream (role `none`). It does **not** close the streams: the data source is a singleton, and the next login in the same process reuses it. Cubits that follow the cache, such as `FamilyRoleCubit`, reset themselves this way.

### Flutter domain entities (`lib/features/family_allowance/domain/entities/`)

Pure Dart plus `equatable` only:
- `Money(int halalas)`
- `FamilyRole { none, parent, child }`
- `FamilyMember(id, name, phone?, avatarUrl?)`
- `ChildSummary(childId, rev, balance, spentToday, spentThisMonth, availableToday, effectiveDailyLimit, leftThisMonth, allowancePaidThisMonth, cardStatus, pendingRequest?, nextDay, updatedAt, syncedAt)`
- `AllowanceSettings`
- `SpendingCategory`, with `isAlwaysBlocked`
- `CardStatus`
- `AllowanceTransaction`, with `TransactionKind` and `DeclineReason`
- `AllowanceRequest`, with `RequestStatus` and `RequestReason`
- `LinkCode(code, qrPayload, expiresAt, state, claimedBy?)`
- `PayoutStatus`

---

## 5. Watch: Swift models (`ios/CiroWatch/Shared/AllowanceModels.swift`)

These replace the starter's client-computed `Decimal` model (R11):

```swift
struct AllowanceSummary: Codable, Equatable, Sendable {
    var childName: String
    var rev: Int
    var balanceHalalas: Int
    var availableTodayHalalas: Int
    var effectiveDailyLimitHalalas: Int
    var leftThisMonthHalalas: Int
    var allowancePaidThisMonthHalalas: Int
    var cardStatus: CardStatus            // active | paused | inactive
    var pendingRequest: AllowanceRequest?
    var lastResolvedRequest: AllowanceRequest?   // for the status chip after an answer
    var limits: Limits                    // perPurchaseMaxHalalas, maxRequestHalalas
    var nextDay: NextDay                  // startsAt, availableTodayHalalas
    var updatedAt: Date                   // server time of the snapshot
}
```

- `AllowanceRequest.Status` adds `expired` and `cancelled`, plus `approvedAmountHalalas` and `parentNote`.
- `AllowanceTransaction.Kind` matches the API's `kind` (contracts) and adds `declineReason`.
- `SnapshotStore` keeps key `allowance.snapshot.v2`. The v1 snapshot is ignored, so an old-format cache is never decoded.
- The Keychain item is service `com.cirochat.zooz.chinaparts.watch.auth`, accounts `accessToken`, `refreshToken`, `userId`, `apiBaseUrl`.
