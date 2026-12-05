---

description: "Task list for 026 Kids Allowance with Apple Watch Companion"
---

# Tasks: Kids Allowance with Apple Watch Companion

**Input**: Design documents from `/specs/026-kids-allowance-watch/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (rest-api, socket-events, push-notifications, watch-connectivity, issuer-provider), quickstart.md

**Tests**: Included. plan.md's exit criteria and contracts/issuer-provider.md require specific suites: backend unit tests (authorization decision, allowance math, Riyadh time, ledger, payout idempotency, ownership checks, token sessions), e2e (`MongoMemoryReplSet` + live Redis, US2-7 concurrency, SC-004 load), Flutter Cubit / local data source / model parsing tests, and a watch XCTest target. Inside each story, write the tests first and confirm they fail.

**Organization**: Tasks are grouped by user story so each story can be built and tested on its own. One story can span three codebases (backend, Flutter, watchOS).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on unfinished tasks in the same phase)
- **[Story]**: The user story the task belongs to (US1–US8)
- Every task names its exact file path(s)

## Path Conventions

- **Flutter (this repo)**: `lib/features/family_allowance/{data,domain,presentation}/`, core changes in `lib/core/`, tests in `test/features/family_allowance/` and `test/core/services/`
- **Backend (sibling repo)**: `../chat-app-backend/` on branch `026-kids-allowance-watch`. New modules go in `../chat-app-backend/src/modules/{wallet,family-core,family,allowance,allowance-requests,cards}/`, and e2e specs in `../chat-app-backend/test/`. Run backend commands from `../chat-app-backend` and commit there separately.
- **watchOS**: `ios/CiroWatch/` (copied from `../CiroWatch`), with Xcode targets inside `ios/Runner.xcodeproj`
- **Native iOS bridges**: `ios/Runner/`
- All money is integer **halalas**. Never use `double` (Dart), floats (TS) or `Decimal` arithmetic (Swift) for amounts.

## Story order

Phases follow priority. Within P2, **US6 comes first** because it is how money reaches a child for manual testing of US2 (spec: "with money added through Story 6"). **US4 comes before US5** because US5's watch flow builds on the watch app that US4 delivers.

| Phase | Story | Priority |
|---|---|---|
| 3 | US1 Link a child + settings | P1 |
| 4 | US2 Purchases within limits | P1 |
| 5 | US6 Parent manages money and card | P2 |
| 6 | US3 Monthly payouts | P2 |
| 7 | US4 Child checks money on phone and watch | P2 |
| 8 | US5 Requests for more money | P2 |
| 9 | US7 Parent monitoring + purchase notifications | P3 |
| 10 | US8 Unlink | P3 |

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: The constitution amendment, plus infra, env, shared utilities and scaffolding in both repos.

### Governance

- [X] T001 Amend the constitution from 1.3.0 to 1.4.0 (MINOR) in `.specify/memory/constitution.md`, in one PR with `speckit-constitution.md`. Merge it before T073 and T179, the first tasks that change the logout sequence (plan Complexity Tracking #2 and #3):
  - **III**: the offline queue and optimistic-write rules apply to chat messages. Money-moving and settings writes are online-only: no offline queue and no optimistic update, and the UI says the action needs a connection (spec FR-073, FR-056)
  - **V-A**: add `WatchSessionService.revokeAndClear()` after `PushNotificationService.dispose()`, and `AllowanceLocalDataSource.clearAll()` after `ChatLocalDataSource.clearAllData()`
  - Governance steps: update the Sync Impact Report comment, the version line and the Last Amended date. Update `speckit-constitution.md` §1 Lifecycle step 4 and §6, and every `.specify/templates/*.md` that quotes principle III or V-A

### Backend

- [X] T002 Confirm `../chat-app-backend` is on branch `026-kids-allowance-watch`, run `npm test` there, and record the baseline failures (expected: `ciro-fuel/cars/cars.controller.spec.ts` and the two `ciro-fuel/wallets` specs, research F7) in `specs/026-kids-allowance-watch/checklists/baseline.md`
- [X] T003 Convert local MongoDB to a single-node replica set in `../chat-app-backend/docker-compose.local.yml`: add the one-shot `mongo-keyfile` service, start `mongodb` with `mongod --replSet rs0 --keyFile /keyfile/key --bind_ip_all`, add the one-shot `mongo-init-replica` service running an idempotent `rs.initiate` (quickstart §1.1), and add `replicaSet=rs0` to the app's `MONGODB_URI`
- [X] T004 [P] Apply the same replica-set changes to `../chat-app-backend/docker-compose.yml`: member host `chat-mongo:27017`, keep the `ciro_mongodb_data` volume. Do not deploy it; the production cut-over is a scheduled step (quickstart §6, Polish phase)
- [X] T005 Add Joi env validation in `../chat-app-backend/src/app.module.ts` for `ISSUER_PROVIDER` (`.valid('stub').default('stub')`), `ALLOWANCE_MAX_AMOUNT_HALALAS` (default 1000000), `ALLOWANCE_MAX_REQUEST_HALALAS` (default 50000), and the optional `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `APNS_WATCH_TOPIC`, `APNS_ENV` (`sandbox|production`), and the optional `OPS_ALERT_WEBHOOK_URL` (URI). Document all of them in `../chat-app-backend/.env.example` (quickstart §1.2)
- [X] T006 [P] Move `AdminKeyGuard` and its spec from `../chat-app-backend/src/modules/reels/admin-key.guard.ts` (+ `admin-key.guard.spec.ts`) to `../chat-app-backend/src/common/guards/admin-key.guard.ts` (+ spec) and update every import in `../chat-app-backend/src/modules/reels/`
- [X] T007 [P] Create `NonProductionGuard` in `../chat-app-backend/src/common/guards/non-production.guard.ts`. It throws `NotFoundException` when `NODE_ENV === 'production'`. Add `non-production.guard.spec.ts`
- [X] T008 [P] Create `../chat-app-backend/src/common/utils/riyadh-time.util.ts` with `riyadhDate(d)`, `riyadhMonth(d)`, `riyadhDayStartUtc(date)`, `nextRiyadhMidnightUtc(d)`, `effectivePayoutDate(month, payoutDay)` (days 29–31 clamp to the month's last day) and `currentAllowanceWindow(payoutDay | null, now)` (calendar month when there is no allowance). Use `Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Riyadh' })` and fixed UTC+3 arithmetic (research R5)
- [X] T009 [P] Write `../chat-app-backend/src/common/utils/riyadh-time.util.spec.ts`: 23:59:59 vs 00:00:00 Riyadh boundaries, a UTC instant that is already the next Riyadh day, payout day 31 in Feb/Apr/leap year, allowance window across month and year boundaries
- [X] T010 [P] Create `OpsAlertService` and a global `OpsAlertModule` in `../chat-app-backend/src/common/ops-alert/ops-alert.service.ts` and `ops-alert.module.ts`, and register the module in `src/app.module.ts`. `alert(code, message, details?)` logs `Logger.error('[OPS ALERT] <code> …')`. When `OPS_ALERT_WEBHOOK_URL` is set, it also POSTs `{ code, message, details, at }` there with Node `fetch` and a 5 s timeout, then logs and swallows any failure. Write `ops-alert.service.spec.ts`: no URL → log only; URL set → exactly one POST; a webhook failure never throws (spec FR-022, SC-006)
- [X] T011 [P] Create e2e helpers `../chat-app-backend/test/helpers/replset.ts` and `../chat-app-backend/test/helpers/users.ts`, following `test/reels.e2e-spec.ts`. `replset.ts` starts `MongoMemoryReplSet.create({ replSet: { count: 1, storageEngine: 'wiredTiger' } })`, boots the Nest app with the same global pipes, filters and interceptors as `src/main.ts`, prefixes Redis keys per run and flushes them in `afterAll`. `users.ts` creates users and signs access tokens with `JwtService`

### Flutter

- [X] T012 [P] Add `local_auth` to `pubspec.yaml` and run `flutter pub get`. Add `NSFaceIDUsageDescription` to `ios/Runner/Info.plist` and `<uses-permission android:name="android.permission.USE_BIOMETRIC"/>` to `android/app/src/main/AndroidManifest.xml`. `MainActivity` already extends `FlutterFragmentActivity`, which `local_auth` requires
- [X] T013 [P] Add `static const bool kDevTools = bool.fromEnvironment('ENABLE_DEV_TOOLS')` and `static const String devAdminApiKey = String.fromEnvironment('DEV_ADMIN_API_KEY')` to `lib/core/theme/app_constants.dart` (research R18)
- [X] T014 [P] Add the constants `allowanceUpdated`, `allowanceRequestCreated`, `allowanceRequestResolved` and `familyLinkClaimed` to `lib/core/network/socket_events.dart` (contracts/socket-events.md)
- [X] T015 [P] Add a shared `allowance` block to `assets/translations/en.json` and `assets/translations/ar.json` with these keys:
  - `allowance.errors.<CODE>` for every code in the contracts/rest-api.md error catalogue, plus `generic` and `offline`
  - `allowance.declineReasons.<REASON>` (7)
  - `allowance.categories.<category>` (12)
  - `allowance.requestReasons.<reason>` (4)
  - `allowance.requestStatus.<status>` (6)
  - `allowance.activityKinds.<kind>` (13)
  - `allowance.cardStatus.<status>` (3)
  - `allowance.lastUpdated`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Shared wallet (ledger), the internal `family-core` module, realtime and push plumbing, the issuer interface, and the Flutter domain, data and cache layers. **No user story can start until this phase is done.**

### Backend: shared wallet module (FR-020–FR-024, FR-061)

- [X] T016 [P] Create the `LedgerAccount` schema in `../chat-app-backend/src/modules/wallet/schemas/ledger-account.schema.ts` with the fields and partial unique indexes from data-model §1.1. Validate `balanceHalalas` with `Number.isSafeInteger`
- [X] T017 [P] Create the `LedgerEntry` schema in `../chat-app-backend/src/modules/wallet/schemas/ledger-entry.schema.ts` with the `EntryType` enum, a unique `idempotencyKey`, the indexes from data-model §1.2, and pre-hooks that throw on `updateOne`, `updateMany`, `findOneAndUpdate`, `replaceOne`, `deleteOne` and `deleteMany` (FR-021 immutability)
- [X] T018 [P] Create the `ReconciliationReport` schema (collection `ledger_reconciliation_reports`, data-model §1.12) in `../chat-app-backend/src/modules/wallet/schemas/reconciliation-report.schema.ts`
- [X] T019 Create `LedgerAccountsRepository` and `LedgerEntriesRepository`, both extending `BaseRepository`, in `../chat-app-backend/src/modules/wallet/repositories/ledger-accounts.repository.ts` and `ledger-entries.repository.ts`. Every method accepts a `ClientSession`. The account repository has a guarded `$inc` (`{ balanceHalalas: { $gte: amount } }`)
- [X] T020 Create `LedgerHealthService` in `../chat-app-backend/src/modules/wallet/ledger-health.service.ts`:
  - `onModuleInit` runs `hello` and sets `ledgerAvailable` from `setName`. When `setName` is missing, it logs `[LEDGER DISABLED] MongoDB is not a replica set` and raises the ops alert `LEDGER_DISABLED` (T010).
  - `assertAvailable()` throws `ServiceUnavailableException({ message, error: 'LEDGER_UNAVAILABLE' })` (research R2)
- [X] T021 Implement `LedgerService` in `../chat-app-backend/src/modules/wallet/ledger.service.ts`:
  - `runInTransaction(fn)` wraps `session.withTransaction`.
  - `post(entry, session)` does the following:
    - inserts the immutable entry
    - debits the debit account with the `$gte` guard, unless that account has `allowNegative`
    - credits the credit account
    - rejects movements on `frozen` accounts (FR-008)
    - rejects amounts that are not safe integers or are ≤ 0
    - on a duplicate `idempotencyKey`, returns the existing entry (idempotent replay)
- [X] T022 Implement `WalletService` in `../chat-app-backend/src/modules/wallet/wallet.service.ts`. These are the only money APIs other modules may call (research R16):
  - `getOrCreateUserWallet(userId, session?)`
  - `createChildAccount(childUserId, session)`
  - `getSystemAccount(code)`, which upserts `card_settlement`, `simulation_funding` and `fuel_migration` with `allowNegative: true`
  - `getBalance(accountId)`
  - `setFrozen(accountId, frozen, session)`
  - `transfer({ type, fromAccountId, toAccountId, amountHalalas, idempotencyKey, initiator, refs }, session)`
- [X] T023 [P] Create an `IdempotencyKey` param decorator in `../chat-app-backend/src/common/decorators/idempotency-key.decorator.ts`. It reads the `Idempotency-Key` header, requires a UUID v4, and otherwise throws `BadRequestException({ message, error: 'IDEMPOTENCY_KEY_REQUIRED' })`
- [X] T024 Create `WalletController` with `GET /wallet/me` in `../chat-app-backend/src/modules/wallet/wallet.controller.ts`: class-level `JwtAuthGuard`, actor from `req.user.userId`, `assertAvailable()` first, and the wallet is created on the first call. Create `WalletModule` in `../chat-app-backend/src/modules/wallet/wallet.module.ts` exporting `WalletService`, `LedgerService` and `LedgerHealthService`
- [X] T025 Create `WalletDevController` with `POST /dev/wallet/simulate/top-up` in `../chat-app-backend/src/modules/wallet/dev/wallet-dev.controller.ts`:
  - guards: `JwtAuthGuard`, `NonProductionGuard` and `AdminKeyGuard`
  - reads the key with `@IdempotencyKey()`
  - posts a `simulated_funding` entry from `system:simulation_funding` to the actor's wallet, with key `simfund:{key}`
  - returns `{ entryId, balanceHalalas }`

  Create `WalletDevModule` in `../chat-app-backend/src/modules/wallet/dev/wallet-dev.module.ts`
- [X] T026 Register `WalletModule` in `../chat-app-backend/src/app.module.ts`. Add a conditional imports list that registers `WalletDevModule`, and every later `*DevModule`, only when `NODE_ENV !== 'production'`
- [X] T027 [P] Write unit tests in `../chat-app-backend/src/modules/wallet/ledger.service.spec.ts` with mocked repositories: a failing `$gte` guard aborts; a frozen account is rejected; a duplicate key returns the existing entry; zero, negative and non-integer amounts throw
- [X] T028 Write `../chat-app-backend/test/ledger-invariants.e2e-spec.ts` against `MongoMemoryReplSet`. Run randomized transfer sequences, including concurrent debits on one account, then assert:
  - for every account, cached `balanceHalalas` equals Σcredits − Σdebits
  - no non-system balance goes below 0
  - the immutability hooks throw
  - replaying a key creates no new entry

### Backend: `family-core` internal module

- [X] T029 [P] Create `../chat-app-backend/src/modules/family-core/family-core.constants.ts` with:
  - `SpendingCategory`: 9 blockable categories plus `gambling`, `alcohol_tobacco` and `adult`
  - `ALWAYS_BLOCKED_CATEGORIES`
  - the enums `DeclineReason`, `RequestStatus`, `RequestReason`, `RequestSource`, `CardStatus` and `ActivityKind`
  - `ALLOWANCE_DEFAULTS`: monthly 0, payout day 1, daily 5000, per-purchase 5000, none blocked, notifications on
- [X] T030 [P] Create `../chat-app-backend/src/modules/family-core/allowance-errors.ts` with one factory per code in the contracts/rest-api.md error catalogue, for example `insufficientFunds()` → `new ConflictException({ message, error: 'INSUFFICIENT_FUNDS' })`. Each factory uses the documented HTTP status
- [X] T031 [P] Create the `FamilyLink` schema in `../chat-app-backend/src/modules/family-core/schemas/family-link.schema.ts` (data-model §1.3): `rev`, a partial unique index on active `childUserId`, and `{ parentUserId, status }`
- [X] T032 [P] Create the `AllowanceSettings` schema in `../chat-app-backend/src/modules/family-core/schemas/allowance-settings.schema.ts` (data-model §1.4, including `payoutsActiveFromMonth`)
- [X] T033 [P] Create the `Card` schema in `../chat-app-backend/src/modules/family-core/schemas/card.schema.ts` (data-model §1.5)
- [X] T034 [P] Create the `CardTransaction` schema in `../chat-app-backend/src/modules/family-core/schemas/card-transaction.schema.ts` (data-model §1.6, unique `{ provider, issuerTxnId }`)
- [X] T035 [P] Create the `AllowancePayout` schema in `../chat-app-backend/src/modules/family-core/schemas/allowance-payout.schema.ts` (data-model §1.7, unique `{ childUserId, month }`)
- [X] T036 [P] Create the `AllowanceRequest` schema in `../chat-app-backend/src/modules/family-core/schemas/allowance-request.schema.ts` (data-model §1.8, partial unique `{ childUserId }` where `status: 'pending'`)
- [X] T037 [P] Create the `DailyLimitBoost` schema in `../chat-app-backend/src/modules/family-core/schemas/daily-limit-boost.schema.ts` (data-model §1.9, unique `{ childUserId, riyadhDate }`)
- [X] T038 Create session-aware repositories extending `BaseRepository` in `../chat-app-backend/src/modules/family-core/repositories/`: `family-links`, `allowance-settings`, `cards`, `card-transactions`, `allowance-payouts`, `allowance-requests` and `daily-limit-boosts` (each `*.repository.ts`). Add `bumpRev(linkId, session)` to `FamilyLinksRepository`
- [X] T039 Implement `FamilyAccessService` in `../chat-app-backend/src/modules/family-core/family-access.service.ts`:
  - `assertParentOf(actorId, childId)` returns the active link, or throws `404 CHILD_NOT_FOUND`
  - `assertLinkedChild(actorId)` returns the active link, or throws `404 NOT_A_LINKED_CHILD`
  - `getRole(userId)` returns `none`, `parent` or `child`
  - `countActiveChildren(parentId)`
- [X] T040 [P] Write `../chat-app-backend/src/modules/family-core/family-access.service.spec.ts`: a stranger, the child acting as a parent, and a former parent after unlink all get `404`; the active parent passes
- [X] T041 [P] Implement pure functions in `../chat-app-backend/src/modules/family-core/allowance-math.ts` (data-model §3):
  - `effectiveDailyLimit(daily, boost)`
  - `availableToday(effective, spent, balance)` = `max(0, min(effective − spent, balance))`
  - `leftThisMonth(paid, spent)`
  - `nextDay(dailyLimit, balance, now)`
- [X] T042 [P] Write `../chat-app-backend/src/modules/family-core/allowance-math.spec.ts`:
  - limit lowered below spent → 0
  - exact limit → 0 left
  - nothing paid → left 0
  - US3-7 carry-over: 40.00 unspent + 300.00 payout → balance 340.00, left 300.00
  - `nextDay` = `min(dailyLimit, balance)`
- [X] T043 Implement `SpendCounterService` in `../chat-app-backend/src/modules/family-core/spend-counter.service.ts`:
  - `reserve(childId, riyadhDate, amount, effectiveLimit)` runs the Lua script from research R3 and returns −1 (miss), −2 (over limit) or the new total
  - `rebuild(childId, riyadhDate)` recomputes from ledger entries with `SET NX EX 172800`
  - `release(childId, riyadhDate, amount, cardTransactionId)` floors at 0 and is idempotent through `SET allowance:comp:{id} 1 NX EX 172800`
  - `get(childId, riyadhDate)` rebuilds on a miss
- [X] T044 Write `../chat-app-backend/src/modules/family-core/spend-counter.service.spec.ts` against live Redis with a per-run key prefix: concurrent reserves never exceed the limit; a miss returns −1; releasing twice decrements once; the counter never drops below 0
- [X] T045 Implement `ChildSummaryService` in `../chat-app-backend/src/modules/family-core/child-summary.service.ts`.

  `getSummary(childUserId)` returns exactly the contracts/rest-api.md `ChildSummary`:
  - balance; spentToday from `SpendCounterService.get`; today's boost only; effective limit; available today
  - `allowanceWindow`; `allowancePaidThisMonthHalalas` and `spentThisMonthHalalas` from ledger entries in the window; `leftThisMonthHalalas`
  - `cardStatus`; `pendingRequest`; `lastResolvedRequest` (most recent non-pending request in the last 24 h); `failedPayout` with `payableUntil`
  - `limits.maxRequestHalalas` from env; `nextDay`; `updatedAt`; `rev`

  Also add `toChildListItem(link)` and `toAllowanceRequestDto(request, settings)`, which sets `exceedsPerPurchaseMax`
- [X] T046 Write `../chat-app-backend/src/modules/family-core/child-summary.service.spec.ts` with mocked repositories: only today's boost counts (US5-6); a refund on a later day does not change spentToday; `failedPayout` disappears after the next payout date

### Backend: realtime, push and issuer plumbing

- [X] T047 Add a public `emitToUser(userId, event, payload)` to `ChatGateway` in `../chat-app-backend/src/modules/chat/chat.gateway.ts`. It calls `this.server.to(\`user:${userId}\`).emit(...)`, logging and swallowing errors. Export `ChatGateway` from `chat.module.ts` and add a test in `chat.gateway.spec.ts`
- [X] T048 Add the optional `locale: 'ar' | 'en'` (default `'ar'`) and the platform value `'apns-watch'` to `../chat-app-backend/src/modules/notifications/device-token.schema.ts`. Create `RegisterDeviceTokenDto` (`token`, `platform` ∈ `fcm|apns|apns-watch`, optional `locale`) in `../chat-app-backend/src/modules/auth/dto/register-device-token.dto.ts`. Use it in `POST /auth/device-token` in `auth.controller.ts`, and persist `locale` in `../chat-app-backend/src/modules/notifications/device-tokens.repository.ts`
- [X] T049 Add `sendToUser(userId, message, { audience: 'phone' | 'watch' | 'all' })` to `../chat-app-backend/src/modules/notifications/push.service.ts`. `message` has `type`, `data`, `render(locale) → { title, body }`, and optional `apnsCategory` and `threadId`. The method:
  - renders the text per token locale
  - sends `fcm` and `apns` tokens through FCM using the contracts/push-notifications.md shape: string-only `data`; `apns.payload.aps.category`, `thread-id` and `sound`; Android `channelId: 'allowance'` with a tag
  - treats `apns-watch` tokens as a no-op for now (US4 wires them up)
- [X] T050 [P] Create `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts` with an ar/en template registry keyed by `allowance.*` type, and `formatSar(halalas, locale)` (`25.00 SAR` / `25.00 ر.س`). The catalogue starts empty; each story adds its own templates
- [X] T051 Implement `AllowanceEventsService` in `../chat-app-backend/src/modules/family-core/allowance-events.service.ts`:
  - `summaryChanged(childId, reason, activityItem?)` builds the summary and emits `allowanceUpdated` to the child and the active parent
  - `requestCreated(request)`, `requestResolved(request)` and `linkClaimed(parentId, child, expiresAt)` emit their socket events
  - `notify(userId, type, vars, audience)` sends a push

  Every method catches and logs its own errors, and is called only after the transaction commits (contracts/socket-events.md)
- [X] T052 Create `FamilyCoreModule` in `../chat-app-backend/src/modules/family-core/family-core.module.ts` and register it in `../chat-app-backend/src/app.module.ts`. It imports `WalletModule`, `ChatModule`, `NotificationsModule`, `RedisModule` and `MongooseModule.forFeature` for the seven schemas. It exports the repositories and services, and has no controllers
- [X] T053 [P] Create the `IssuerProvider` interface, the `ISSUER_PROVIDER` symbol and the `IssuerEvent` types exactly as in contracts/issuer-provider.md, in `../chat-app-backend/src/modules/cards/issuer/issuer-provider.ts`. Create `StubIssuerProvider` in `../chat-app-backend/src/modules/cards/issuer/stub-issuer.provider.ts`, plus `stub-issuer.provider.spec.ts`:
  - `issueCard` → `stub_<uuid>` with a random 4-digit last4
  - freeze, unfreeze and terminate resolve immediately
  - `parseWebhook` throws `NotImplementedException`
  - `formatAuthorizationResponse` returns the result unchanged
- [X] T054 Create `CardsModule` in `../chat-app-backend/src/modules/cards/cards.module.ts`. It provides `ISSUER_PROVIDER` through a `useFactory` on the `ISSUER_PROVIDER` env var, the same pattern as `../chat-app-backend/src/modules/reels/moderation/moderation-provider.ts`, imports `FamilyCoreModule`, and exports `ISSUER_PROVIDER`. Register it in `src/app.module.ts`

### Flutter: domain, data, cache, realtime, core services

- [X] T055 Add an optional `code` (the backend `error` value) and `statusCode` to `ServerFailure` in `lib/core/error/failures.dart`. Fill them in `fromResponse` from the `{ success: false, error, message, statusCode }` envelope, keep the existing constructors compatible, and include `code` in `props`
- [X] T056 [P] Create the `Money` value object in `lib/features/family_allowance/domain/entities/money.dart`: `int halalas`, `static Money? tryParse(String)` with `^\d{1,7}(\.\d{1,2})?$` and no `double` (FR-020), comparison and `+`/`-` operators, and `Equatable`
- [X] T057 [P] Create the `FamilyRole` enum (`none`, `parent`, `child`), `FamilyMember(id, name, phone?, avatarUrl?)` and `FamilyState(role, parent, children, syncedAt)` in `lib/features/family_allowance/domain/entities/family_role.dart`
- [X] T058 [P] Create the `SpendingCategory` enum, with `isAlwaysBlocked` and wire-name mapping, in `lib/features/family_allowance/domain/entities/spending_category.dart`
- [X] T059 [P] Create `ChildSummary`, `CardStatus`, `FailedPayout`, `AllowanceLimits`, `NextDay` and `ChildListItem` in `lib/features/family_allowance/domain/entities/child_summary.dart` (data-model §4, contracts/rest-api.md)
- [X] T060 [P] Create `AllowanceSettings` (including `alwaysBlockedCategories` and `nextPayoutDate`) in `lib/features/family_allowance/domain/entities/allowance_settings.dart`
- [X] T061 [P] Create `ActivityItem` with `ActivityKind` (13 kinds), `MoneyDirection` and `DeclineReason` in `lib/features/family_allowance/domain/entities/activity_item.dart`
- [X] T062 [P] Create `AllowanceRequest` with `RequestStatus`, `RequestReason` and `RequestSource` in `lib/features/family_allowance/domain/entities/allowance_request.dart`
- [X] T063 [P] Create `LinkCode(code, qrPayload, expiresAt, state, claimedBy?)` in `lib/features/family_allowance/domain/entities/link_code.dart`
- [X] T064 Create data models in `lib/features/family_allowance/data/models/`: `child_summary_model.dart`, `child_list_item_model.dart`, `allowance_settings_model.dart`, `activity_item_model.dart`, `allowance_request_model.dart`, `link_code_model.dart`, `family_state_model.dart` and `wallet_balance_model.dart`.
  - Each has `fromJson`, `toDbMap` and `fromDbMap`.
  - Nested maps are read with `Map<String, dynamic>.from(x as Map)` after an `is Map` check (IV-A).
  - Unknown enum values map to a safe fallback.
- [X] T065 [P] Write `test/features/family_allowance/data/models/models_parsing_test.dart`. Use `Map<dynamic, dynamic>` fixtures shaped like socket payloads (nested `summary`, `transaction` and `request`) and REST fixtures for every model. Cover nulls and unknown enum values
- [X] T066 Implement `AllowanceLocalDataSource` (`@lazySingleton`) in `lib/features/family_allowance/data/datasources/allowance_local_data_source.dart`:
  - opens `ciro_allowance.db` schema v1 with the seven tables and indexes from data-model §4
  - `upsert*` methods ignore any payload whose `rev` is lower than the stored one
  - transaction and request rows are written with `INSERT OR REPLACE` by server id
  - broadcast streams: `watchFamilyState`, `watchParentWallet`, `watchChildren`, `watchChildSummary(id)`, `watchChildSelf`, `watchSettings(childId)`, `watchTransactions(childId)`, `watchPendingRequests` and `watchMyRequests`
  - `clearAll()` deletes every row and emits empty values on every stream (role `none`). It must **not** close the streams: the data source is a singleton, and the next login in the same process reuses it
- [X] T067 Write `test/features/family_allowance/data/datasources/allowance_local_data_source_test.dart` with `sqflite_common_ffi`: the rev guard drops stale payloads; transactions dedupe by id; streams emit after upsert; `clearAll` empties every table; after `clearAll` every stream emits its empty value, and a later upsert still emits (logout, then login in the same process)
- [X] T068 [P] Create `lib/features/family_allowance/data/datasources/allowance_api.dart`, the shared helper for every allowance remote data source:
  - Dio with `AppConstants.apiBaseUrl`
  - unwraps the `{ success, data }` envelope
  - maps a `DioException` with a body to `ServerFailure(code: error)`
  - maps connection errors to `ServerFailure(code: 'OFFLINE')`
- [X] T069 Add listener lists to `lib/core/network/socket_service.dart`: `add/remove` methods for `AllowanceUpdated`, `AllowanceRequestCreated`, `AllowanceRequestResolved` and `FamilyLinkClaimed` listeners. Register the handlers in `_setupListeners()` with the IV-A `data == null || data is! Map` / `Map<String, dynamic>.from(data)` pattern, iterating over `List.of(listeners)` (contracts/socket-events.md)
- [X] T070 Implement `BiometricGateService` (`@lazySingleton`) in `lib/core/services/biometric_gate_service.dart`. It wraps `LocalAuthentication.authenticate` with passcode fallback allowed (not biometric-only) and sticky auth, and returns `BiometricResult.passed | cancelled | unavailable` (research R13, FR-014)
- [X] T071 [P] Write `test/core/services/biometric_gate_service_test.dart` with a mocked `LocalAuthentication`: passed, cancelled, and a device with no biometrics that falls back to the passcode
- [X] T072 Implement `AllowanceRealtimeSync` (`@lazySingleton`) in `lib/features/family_allowance/data/realtime/allowance_realtime_sync.dart`:
  - `start()` and `stop()` register and unregister the `SocketService` listeners
  - `allowanceUpdated` upserts `summary` into `children` (parent role) or `child_self` (child role), and `transaction` into `allowance_transactions`, through the rev guard
  - `handlePush(Map data)` refreshes the affected child
  - leaves clear extension points (one method per `reason` / event) for later stories
- [X] T073 Wire `AllowanceRealtimeSync` into `lib/features/auth/presentation/bloc/auth_cubit.dart`: call `start()` after authentication is verified and `stop()` on logout. Add `AllowanceLocalDataSource.clearAll()` to the logout sequence right after `ChatLocalDataSource.clearAllData()` (the first new V-A step, allowed by the amendment in T001; research R8)
- [X] T074 [P] Write `test/features/family_allowance/data/realtime/allowance_realtime_sync_test.dart` with a mock `SocketService` and local data source: `Map<dynamic, dynamic>` payloads are upserted; a stale `rev` is ignored; `stop()` removes every listener
- [X] T075 Handle `allowance.*` push types in `lib/core/services/push_notification_service.dart`:
  - create the Android channel `allowance`
  - show foreground messages with `flutter_local_notifications`, using iOS `threadIdentifier = allowance:<childId>`
  - call `AllowanceRealtimeSync.handlePush(data)`
  - route taps for the child role to `/wallet`; parent routes are added per story
  - send `locale` (`ar` | `en`, from the current EasyLocalization locale) in the `POST /auth/device-token` body, and send it again when the app language changes (research R12)
- [X] T076 [P] Create `lib/features/family_allowance/presentation/widgets/money_text.dart`, which formats with `NumberFormat.currency(locale, name: 'SAR', decimalDigits: 2)` from halalas. Create `amount_input.dart`, which reuses `lib/features/payment/presentation/widgets/wallet_numpad.dart` and validates with `Money.tryParse`, rejecting zero and more than 2 decimals
- [X] T077 [P] Create `lib/features/family_allowance/presentation/widgets/last_updated_label.dart`, a relative "Updated …" label from `syncedAt` (FR-074). Create `allowance_error_text.dart`, which maps `ServerFailure.code` to `allowance.errors.<code>` with a `generic` fallback and never shows raw backend messages (constitution VII)
- [X] T078 Run `dart run build_runner build --delete-conflicting-outputs` to regenerate `lib/core/di/injection.config.dart`, then check that `flutter analyze` is clean

**Checkpoint**: Ledger, family-core, realtime and push plumbing, and the Flutter cache layers are ready. User stories can start.

---

## Phase 3: User Story 1 - Parent links a child and sets their allowance and limits (Priority: P1) 🎯 MVP

**Goal**: A parent and a child link through a one-time QR code that both sides confirm. The parent sets every allowance setting, and the child sees them read-only.

**Independent Test**: Using one parent account and one child account, link them with the QR code and set every setting. The child's app shows the allowance view with the configured limits (read-only) within 5 s. Used or expired codes are refused, and the child cannot change settings (quickstart §2 "Link" and "Settings", §3 steps 1–3).

### Tests for User Story 1

- [X] T079 [P] [US1] Write `../chat-app-backend/src/modules/family/link-codes.service.spec.ts`:
  - the code is 128-bit base64url with `EX 600`
  - a new code replaces the parent's previous unused code
  - claim compare-and-set succeeds once; a second claim gets `LINK_CODE_ALREADY_USED`
  - the TTL is kept after a claim
  - an unknown or expired code gets `LINK_CODE_INVALID_OR_EXPIRED`
- [X] T080 [P] [US1] Write `../chat-app-backend/src/modules/family/family.service.spec.ts`:
  - each refusal returns its code: `CANNOT_LINK_SELF`, `CHILD_ALREADY_LINKED`, `ACCOUNT_IS_PARENT`, `ACCOUNT_IS_CHILD`, `MAX_CHILDREN_REACHED` (10), and confirming before a claim → `LINK_CODE_NOT_CLAIMED`
  - confirm creates the link, the child account, default settings and the card in one transaction
  - confirm freezes the child's own `user_wallet`
  - confirm deletes the code
- [X] T081 [P] [US1] Write the settings tests in `../chat-app-backend/src/modules/allowance/allowance.service.spec.ts`:
  - US1-6: `PER_PURCHASE_ABOVE_DAILY_LIMIT`
  - always-blocked categories are rejected inside `blockedCategories`
  - `payoutsActiveFromMonth` is set each time the amount goes from 0 to above 0, including when an allowance is turned back on (research R14)
  - `rev` is bumped, and `allowanceUpdated{reason:'settings'}` is emitted after commit to both parent and child
- [X] T082 [US1] Create `../chat-app-backend/test/allowance.e2e-spec.ts` with a US1 block:
  - the full link flow over HTTP (create → preview → claim → current → confirm)
  - used and expired codes are refused
  - `GET /family/me` returns the right roles for parent, child and none
  - a child calling `PUT /allowance/children/:id/settings` → `404`
  - a stranger calling `GET /allowance/children/:id/summary` → `404 CHILD_NOT_FOUND`
- [X] T083 [P] [US1] Write `test/features/family_allowance/presentation/bloc/family_role_cubit_test.dart` with `bloc_test`: the cached role is emitted first and then refreshed from `GET /family/me`; when offline, the cached role is kept; after the local data source's `clearAll()`, the role becomes `none` (logout reset)
- [X] T084 [P] [US1] Write `test/features/family_allowance/presentation/bloc/link_child_cubit_test.dart`:
  - a code is issued with a countdown
  - the claimed stream moves to the confirm step with the child's name and phone
  - the countdown reaching 0 → expired
  - on resume, the cubit falls back to `GET /family/link-codes/current`
  - confirm → linked, and the child row is upserted
- [X] T085 [P] [US1] Write `test/features/family_allowance/presentation/bloc/link_to_parent_cubit_test.dart`:
  - the scanner parses `cirochat://family/link?c=<code>` and rejects other payloads
  - preview shows the parent's name
  - every error code maps to its own state
  - claim → waiting for the parent
  - `allowanceUpdated{linked}` → linked
- [X] T086 [P] [US1] Write `test/features/family_allowance/presentation/bloc/child_settings_cubit_test.dart`:
  - a per-purchase maximum above the daily limit blocks saving
  - amounts with more than 2 decimals are rejected
  - a cancelled biometric check → `cancelled` state and no network call
  - a successful save upserts the cache

### Backend implementation for User Story 1

- [X] T087 [P] [US1] Create `LinkCodeDto` (`code`: non-empty base64url string, max 64 chars) in `../chat-app-backend/src/modules/family/dto/link-code.dto.ts`
- [X] T088 [US1] Implement `LinkCodesService` in `../chat-app-backend/src/modules/family/link-codes.service.ts`:
  - JSON stored at `family:link:{code}` with `EX 600`
  - a pointer key `family:link:current:{parentUserId}` with the same TTL; add it to `specs/026-kids-allowance-watch/data-model.md` §2
  - a Lua compare-and-set `issued → claimed` that keeps the TTL
  - `get`, `getCurrentForParent` and `delete`
- [X] T089 [US1] Implement `CardsService.issueCardForLink(childUserId, displayName)` and `CardsService.insertCard(link, issued, session)` in `../chat-app-backend/src/modules/cards/cards.service.ts`. Call the issuer before the transaction starts and insert the `cards` row (`status: 'active'`) inside it. Export `CardsService` from `CardsModule`
- [X] T090 [US1] Implement `FamilyService` in `../chat-app-backend/src/modules/family/family.service.ts`:
  - `createLinkCode`, refused with `ACCOUNT_IS_CHILD` or `MAX_CHILDREN_REACHED`
  - `getCurrentLinkCode` and `cancelLinkCode`
  - `preview`, which has no side effects (FR-002)
  - `claim`, which emits `familyLinkClaimed` to the parent through `AllowanceEventsService.linkClaimed`
  - `confirm`, which in one `runInTransaction`:
    - re-checks the role rules and the 10-children limit
    - inserts `family_links` with both confirmation times and `rev: 1`
    - calls `WalletService.createChildAccount`
    - inserts the default `allowance_settings` and the card
    - freezes the child's existing `user_wallet` (FR-008)

    After commit it deletes the code and emits `allowanceUpdated{reason:'linked'}` to the child
  - `getMe`, which returns the role, the parent and `ChildListItem[]`
- [X] T091 [US1] Create `FamilyController` in `../chat-app-backend/src/modules/family/family.controller.ts` with class `JwtAuthGuard` and the routes from contracts/rest-api.md: `GET /family/me`, `POST /family/link-codes`, `GET`/`DELETE /family/link-codes/current`, `POST /family/link-codes/preview`, `POST /family/link-codes/claim` and `POST /family/link-codes/current/confirm`. Rate-limit preview and claim with `@UseGuards(ThrottlerGuard)` and `@Throttle` at 10/min. Create `FamilyModule` in `../chat-app-backend/src/modules/family/family.module.ts`, importing `FamilyCoreModule`, `CardsModule` and `WalletModule`, and register it in `src/app.module.ts`
- [X] T092 [P] [US1] Create `UpdateAllowanceSettingsDto` in `../chat-app-backend/src/modules/allowance/dto/update-allowance-settings.dto.ts`. All fields are required:
  - amounts use `@IsInt()` with `@Max(ALLOWANCE_MAX_AMOUNT_HALALAS)`
  - `monthlyAmountHalalas` ≥ 0
  - `payoutDay` is 1–31
  - `dailyLimitHalalas` and `perPurchaseMaxHalalas` ≥ 1
  - `blockedCategories` is a subset of the blockable categories
  - `purchaseNotifications` is a boolean
- [X] T093 [US1] Implement the settings and summary parts of `AllowanceService` in `../chat-app-backend/src/modules/allowance/allowance.service.ts`:
  - `getSettings(actor, childId)` and `getMySettings(actor)`, both including `alwaysBlockedCategories` and `nextPayoutDate`
  - `updateSettings`:
    - US1-6 check → `400 PER_PURCHASE_ABOVE_DAILY_LIMIT`
    - sets `payoutsActiveFromMonth` per research R14 on every change from 0 to above 0
    - runs in a transaction with `bumpRev`
    - after commit, emits `allowanceUpdated{reason:'settings'}` to both parent and child
  - `getChildSummary` and `getMySummary` through `ChildSummaryService`
- [X] T094 [US1] Create `AllowanceController` in `../chat-app-backend/src/modules/allowance/allowance.controller.ts` with class `JwtAuthGuard` and these routes:
  - `GET /allowance/children/:childId/summary` and `GET /allowance/me/summary`
  - `GET /allowance/children/:childId/settings` and `GET /allowance/me/settings`
  - `PUT /allowance/children/:childId/settings`

  There is no child write route (FR-007). Create `AllowanceModule` in `../chat-app-backend/src/modules/allowance/allowance.module.ts` and register it in `src/app.module.ts`

### Flutter implementation for User Story 1

- [X] T095 [P] [US1] Create `FamilyRemoteDataSource` in `lib/features/family_allowance/data/datasources/family_remote_data_source.dart` with `getMe`, `createLinkCode`, `getCurrentLinkCode`, `cancelLinkCode`, `preview(code)`, `claim(code)` and `confirm()`, all through `allowance_api.dart`
- [X] T096 [P] [US1] Create `AllowanceRemoteDataSource` in `lib/features/family_allowance/data/datasources/allowance_remote_data_source.dart` with `getChildSummary`, `getMySummary`, `getChildSettings`, `getMySettings` and `updateSettings`
- [X] T097 [P] [US1] Create the `FamilyRepository` and `AllowanceRepository` interfaces in `lib/features/family_allowance/domain/repositories/family_repository.dart` and `allowance_repository.dart`. They return `Either<Failure, T>` and expose the cache streams
- [X] T098 [US1] Implement `FamilyRepositoryImpl` and `AllowanceRepositoryImpl` (`@LazySingleton(as: …)`) in `lib/features/family_allowance/data/repositories/family_repository_impl.dart` and `allowance_repository_impl.dart`. Each call goes network → `AllowanceLocalDataSource` upsert → `Right`, and streams come from the local data source
- [X] T099 [US1] Extend `lib/features/family_allowance/data/realtime/allowance_realtime_sync.dart`:
  - `familyLinkClaimed` → a broadcast `linkClaimed` stream for the QR screen
  - `allowanceUpdated{linked}` → `FamilyRepository.refresh()`
  - `allowanceUpdated{settings}` → refetch the settings: that child's for a parent, its own for a child (US1-4)
- [X] T100 [P] [US1] Create `FamilyRoleCubit` and its state in `lib/features/family_allowance/presentation/bloc/family_role_cubit.dart`. It watches `family_state` and refreshes on start and on app resume. Its state comes only from the cache, so the logout `clearAll()` resets it to `none` without an extra V-A step
- [X] T101 [P] [US1] Create `LinkChildCubit` and its state in `lib/features/family_allowance/presentation/bloc/link_child_cubit.dart`:
  - create the code and run the countdown timer, cancelled in `close()`
  - listen to the `linkClaimed` stream and fall back to `GET current` on resume
  - confirm, then upsert the child
  - cancel the code when the flow is abandoned
- [X] T102 [P] [US1] Create `LinkToParentCubit` and its state in `lib/features/family_allowance/presentation/bloc/link_to_parent_cubit.dart`: parse the scanned payload → preview → claim → wait for `linked`, with error states per code
- [X] T103 [P] [US1] Create `ChildrenListCubit` and its state in `lib/features/family_allowance/presentation/bloc/children_list_cubit.dart`. It watches `children` and refreshes through `GET /family/me`
- [X] T104 [P] [US1] Create `ChildSettingsCubit` and its state in `lib/features/family_allowance/presentation/bloc/child_settings_cubit.dart`:
  - load the settings and validate the fields, including US1-6
  - inject `BiometricGateService` through the constructor and call it before saving
  - map failure codes
- [X] T105 [P] [US1] Create the first version of `ChildDetailCubit` and its state in `lib/features/family_allowance/presentation/bloc/child_detail_cubit.dart`: watch the child's summary row and refresh through `GET /allowance/children/:id/summary`
- [X] T106 [P] [US1] Create the first version of `ChildAllowanceCubit` and its state in `lib/features/family_allowance/presentation/bloc/child_allowance_cubit.dart`: watch `child_self` and the child's own settings, and refresh on start
- [X] T107 [P] [US1] Create widgets in `lib/features/family_allowance/presentation/widgets/`:
  - `qr_countdown.dart`
  - `category_chips.dart`: always-blocked categories shown locked; supports a read-only mode
  - `child_tile.dart`: avatar through `UrlUtils.resolveMediaUrl`, name, balance, spent today, card status and a pending badge. This also covers US7-1
  - `children_section.dart`: the "My children" list with an "Add child" button, plus a "Link to a parent" entry for role `none`
- [X] T108 [US1] Build `AddChildQrPage` in `lib/features/family_allowance/presentation/pages/parent/add_child_qr_page.dart`:
  - `qr_flutter` QR of `qrPayload` with the countdown
  - a confirm step showing the child's name and phone (FR-003)
  - an expired state with a "New code" action
- [X] T109 [US1] Build `LinkToParentScanPage` in `lib/features/family_allowance/presentation/pages/child/link_to_parent_scan_page.dart`, using `mobile_scanner` with the controller disposed. Build `LinkConfirmPage` in `lib/features/family_allowance/presentation/pages/child/link_confirm_page.dart`: the parent's name, Confirm, a waiting-for-parent state, and the specific error messages
- [X] T110 [US1] Build `ChildSettingsPage` in `lib/features/family_allowance/presentation/pages/parent/child_settings_page.dart` with these fields, saved behind the biometric check:
  - monthly amount
  - payout day picker (1–31), with a note that days past the month's end pay on its last day
  - daily limit
  - per-purchase maximum, with an inline US1-6 error
  - category chips
  - purchase-notifications switch (FR-013)
- [X] T111 [US1] Build the first version of `ChildDetailPage` in `lib/features/family_allowance/presentation/pages/parent/child_detail_page.dart`: a header with the child's name and avatar and a Settings action. Later stories add figures and actions
- [X] T112 [US1] Build the first version of `ChildAllowanceHomePage` in `lib/features/family_allowance/presentation/pages/child/child_allowance_home_page.dart`. It shows a read-only limits section (FR-071, US1-5) with no edit controls: daily limit, per-purchase maximum, monthly amount and payout day, and the blocked and always-blocked categories through read-only `category_chips`
- [X] T113 [US1] Embed `ChildrenSection` in `lib/features/payment/presentation/pages/wallet_home_screen.dart` for the `parent` and `none` roles
- [X] T114 [US1] Update routing in `lib/core/routing/app_router.dart`:
  - provide `FamilyRoleCubit` above the wallet routes
  - `/wallet` branches on the cached role: child → `ChildAllowanceHomePage`, otherwise `WalletHomeScreen` (FR-076)
  - add `/wallet/children/add`, `/wallet/children/:childId`, `/wallet/children/:childId/settings` and `/wallet/allowance/link`, each with its `BlocProvider`
- [X] T115 [P] [US1] Add the US1 strings to `assets/translations/en.json` and `assets/translations/ar.json`: add child, QR countdown, the confirm steps on both sides, link errors, settings labels and validation, and the read-only limits section
- [X] T116 [US1] Run `dart run build_runner build --delete-conflicting-outputs` and `flutter analyze`, and fix any warnings

**Checkpoint**: Linking and settings work end to end; testable through quickstart §2 (Link + Settings) and §3 steps 1–3.

---

## Phase 4: User Story 2 - Child makes purchases within the limits (Priority: P1)

**Goal**: Each simulated purchase is approved only if it passes every rule in the FR-040 order. Otherwise it is declined with a recorded reason. Concurrent purchases never exceed a limit or the balance, and refunds credit the balance.

**Independent Test**: Seed a linked child with a balance and limits. Submit purchases that hit each rule, including two at the same moment, plus refunds. Check approvals, decline reasons, the balance, spent today and available today. Use curl (quickstart §2 US2 block), or the hidden simulator screen on a dev build.

### Tests for User Story 2

- [X] T117 [P] [US2] Write table tests in `../chat-app-backend/src/modules/cards/authorization/decide-authorization.spec.ts`:
  - US2-1..6
  - FR-040 order when several rules fail at once
  - `inactive` → `CARD_INACTIVE`
  - an always-blocked category is declined
  - a purchase exactly equal to the limit is approved; one halala more is declined
  - limit lowered below spent → `OVER_DAILY_LIMIT`
  - amounts ≤ 0 or non-integer throw
- [X] T118 [P] [US2] Write `../chat-app-backend/src/modules/cards/card-authorization.service.spec.ts`:
  - a Redis miss → rebuild → one retry
  - a `$gte` guard failure → `INSUFFICIENT_BALANCE`, with the counter released exactly once even if compensation runs twice
  - more than 1,500 ms → `SERVICE_UNAVAILABLE` recorded, with no ledger entry
  - ledger unavailable → `SERVICE_UNAVAILABLE`
  - a duplicate `issuerTxnId` returns the first outcome
  - reversal and clearing, which only a real issuer sends and the simulator cannot (contracts/issuer-provider.md):
    - a reversal credits the amount back and releases the same-day counter once
    - a clearing for the same amount marks the purchase `settled`
    - a clearing for a different amount posts one `clearing_adjustment`
    - replaying either one is idempotent
- [X] T119 [US2] Write `../chat-app-backend/test/card-events.e2e-spec.ts` (`MongoMemoryReplSet` plus live Redis with a per-run prefix; seed balances with `WalletService.transfer`):
  - US2-1..6, 8 and 9 through `POST /dev/cards/simulate/purchase` and `/refund`
  - US2-7: two 30.00 purchases through `Promise.all` with 40.00 available → exactly one approved
  - the concurrency edge cases (spec Edge Cases, FR-042), each sent through `Promise.all`:
    - a pull-back and a purchase that together exceed the balance → exactly one succeeds, and the balance never goes below 0.00
    - a request approval and a purchase → the purchase is decided entirely before the approval (old limit) or entirely after it (new limit), never with a mix
    - a refund and a purchase → spent today and the balance both match the committed movements
  - refunds:
    - a same-day refund lowers spentToday; a later-day refund does not
    - partial refunds are allowed
    - a refund above what remains → `409 REFUND_EXCEEDS_REMAINING`
    - a refund on a paused card is still credited
  - `/dev/*` without `x-admin-key` → `401`

### Backend implementation for User Story 2

- [X] T120 [P] [US2] Implement the pure `decideAuthorization()` with the order from research R7 in `../chat-app-backend/src/modules/cards/authorization/decide-authorization.ts`
- [X] T121 [US2] Implement `CardAuthorizationService.authorize(event, source)` in `../chat-app-backend/src/modules/cards/card-authorization.service.ts`, following research R3 steps 1–5:
  1. Load a snapshot: card, link, settings, today's boost and the child balance.
  2. Run `decideAuthorization`.
  3. Reserve in Redis with Lua against `daily + boost`.
  4. In one transaction: insert `card_transactions` and the `purchase` entry `card:{provider}:{issuerTxnId}` (child_balance → `system:card_settlement`), then call `bumpRev`.
  5. If the guard fails, compensate.

  Rules:
  - the 1,500 ms budget is enforced with `Promise.race`, and the service fails closed with a recorded `SERVICE_UNAVAILABLE`
  - declined attempts are recorded with no ledger entry (FR-043)
  - after commit, call `AllowanceEventsService.summaryChanged(childId, 'purchase' | 'purchase_declined', activityItem)`
- [X] T122 [US2] Implement `refund()`, `reverse()` and `settle()` in `../chat-app-backend/src/modules/cards/card-authorization.service.ts`:
  - **refund**:
    - in the same transaction, a guarded `$inc` of `refundedHalalas` up to the original amount (`409 REFUND_EXCEEDS_REMAINING`)
    - credits the `child_balance`, or the former parent's `user_wallet` when the link captured on the original is `unlinked` (key `card-refund:{provider}:{issuerTxnId}`)
    - releases the counter when the original's `riyadhDate` is today
  - **reversal**: credits back with key `card-rev:…` and releases the same-day counter
  - **clearing**: the same amount → `settled`; a different amount → a `clearing_adjustment` entry

  Reversal and clearing come only from a real issuer (contracts/issuer-provider.md). The simulator cannot send them, so T118 covers them with unit tests
- [X] T123 [US2] Implement `CardEventsService.handle(event, source)` in `../chat-app-backend/src/modules/cards/card-events.service.ts`: dispatch on `kind`, resolve the card by `cardRef`, stay idempotent on `(provider, issuerTxnId)`, and for `card_status` reconcile `cards.status` and log it
- [X] T124 [US2] Create `CardsDevController` in `../chat-app-backend/src/modules/cards/dev/cards-dev.controller.ts` (`JwtAuthGuard`, `NonProductionGuard`, `AdminKeyGuard`) with `POST /dev/cards/simulate/purchase` and `POST /dev/cards/simulate/refund`:
  - target card: an acting child uses their own card; a parent must pass `childId`, checked with `assertParentOf`
  - builds `IssuerEvent`s with `issuerTxnId = 'sim_' + randomUUID()` and calls `CardEventsService.handle(event, 'simulation')`
  - returns the contract response, including `summary`

  Create `CardsDevModule` in `../chat-app-backend/src/modules/cards/dev/cards-dev.module.ts` and register it only for non-production
- [X] T125 [US2] Implement `ActivityFeedService` in `../chat-app-backend/src/modules/allowance/activity-feed.service.ts`. It merges the child's ledger entries, declined `card_transactions`, resolved requests and failed payouts into `ActivityItem`s:
  - all 13 kinds in contracts/rest-api.md
  - `direction` from the child's point of view, `declineReason`, `initiator`
  - opaque cursor pagination, newest first, `limit` 1–100 (default 30)

  Add `GET /allowance/children/:childId/transactions` and `GET /allowance/me/transactions` to `allowance.controller.ts`
- [X] T126 [US2] Add the `allowance.purchaseDeclined` template (child; ar/en; merchant, amount, reason) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`. Send it after every declined authorization from `card-authorization.service.ts`. Approved purchases send the child nothing (US2-10)

### Flutter implementation for User Story 2 (hidden simulator, FR-060–062)

- [X] T127 [P] [US2] Write `test/features/family_allowance/presentation/bloc/allowance_simulator_cubit_test.dart`:
  - one purchase shows its outcome and reason
  - N simultaneous purchases are started together through `Future.wait`, not awaited one by one
  - the refund amount is validated
  - each parent top-up tap uses a new `Idempotency-Key`
- [X] T128 [P] [US2] Create `AllowanceDevRemoteDataSource` in `lib/features/family_allowance/data/datasources/allowance_dev_remote_data_source.dart` with `simulatePurchase`, `simulateRefund` and `simulateParentTopUp`. Every request sends the header `x-admin-key: AppConstants.devAdminApiKey`, and top-ups also send `Idempotency-Key`
- [X] T129 [US2] Create the `AllowanceDevRepository` interface in `lib/features/family_allowance/domain/repositories/allowance_dev_repository.dart` and its implementation in `lib/features/family_allowance/data/repositories/allowance_dev_repository_impl.dart`. The implementation upserts returned summaries into the local cache
- [X] T130 [US2] Create `AllowanceSimulatorCubit` and its state in `lib/features/family_allowance/presentation/bloc/allowance_simulator_cubit.dart`: a single purchase, N simultaneous purchases through `Future.wait` (FR-062), a refund against a chosen approved purchase, and a parent top-up (FR-061)
- [X] T131 [P] [US2] Create `lib/features/family_allowance/presentation/widgets/decline_reason_text.dart`, which shows the localized `allowance.declineReasons.*` text
- [X] T132 [US2] Build `AllowanceSimulatorPage` in `lib/features/family_allowance/presentation/pages/dev/allowance_simulator_page.dart`:
  - a child picker (parent role)
  - merchant, category (all 12, including always-blocked) and amount
  - a simultaneous count N
  - refunds against recent approved purchases
  - parent top-up
  - a results list with outcome, decline reason and the updated figures
- [X] T133 [US2] Register `/wallet/dev/allowance-simulator` in `lib/core/routing/app_router.dart` only when `AppConstants.kDevTools` is true. Add the hidden entry (7 taps on the header), guarded by `kDevTools`, to `lib/features/payment/presentation/pages/wallet_home_screen.dart` and `lib/features/family_allowance/presentation/pages/child/child_allowance_home_page.dart`
- [X] T134 [P] [US2] Add the simulator strings to `assets/translations/en.json` and `assets/translations/ar.json`

**Checkpoint**: Purchase rules, concurrency and refunds are verifiable by e2e and by the simulator. US1 + US2 form the core MVP.

---

## Phase 5: User Story 6 - Parent manages money and the card directly (Priority: P2)

**Goal**: The parent can top up a child from their wallet, pull unspent money back, and pause or resume the card instantly. The parent's real wallet balance is shown (FR-026).

**Independent Test**: For a linked child, add money, pull some back, pause the card, try a purchase, resume the card, and try again. Check both balances, the movement records and the decline reasons.

### Tests for User Story 6

- [X] T135 [P] [US6] Add balance-control tests to `../chat-app-backend/src/modules/allowance/allowance.service.spec.ts`:
  - top-up with too little in the wallet → `INSUFFICIENT_FUNDS`
  - US6-3: a pull-back above the balance → `409 AMOUNT_EXCEEDS_CHILD_BALANCE`
  - a replay with the same `Idempotency-Key` returns the same `entryId`
  - `rev` is bumped
  - events fire only after commit
- [X] T136 [P] [US6] Write `../chat-app-backend/src/modules/cards/cards.service.spec.ts`: pause and resume flip the status and bump `rev`; an inactive card → `409 CARD_INACTIVE`; the issuer freeze or unfreeze job is enqueued after commit
- [X] T137 [US6] Add a US6 block to `../chat-app-backend/test/allowance.e2e-spec.ts`: US6-1..4, including a purchase after pausing → `CARD_PAUSED` and the same purchase after resuming → approved
- [X] T138 [P] [US6] Write `test/features/family_allowance/presentation/bloc/parent_wallet_cubit_test.dart` (cached balance, then refreshed) and the money-move tests in `child_detail_cubit_test.dart`:
  - top-up and pull-back go through the biometric check; a cancelled check makes no call
  - a retry of the same intent reuses its `Idempotency-Key`
  - `INSUFFICIENT_FUNDS` and `AMOUNT_EXCEEDS_CHILD_BALANCE` are mapped
  - pause and resume work

### Backend implementation for User Story 6

- [X] T139 [P] [US6] Create `AmountDto` (`amountHalalas`: `@IsInt() @Min(1) @Max(ALLOWANCE_MAX_AMOUNT_HALALAS)`) in `../chat-app-backend/src/modules/allowance/dto/amount.dto.ts`
- [X] T140 [US6] Implement `topUp` and `pullBack` in `../chat-app-backend/src/modules/allowance/allowance.service.ts`:
  - one transaction: `WalletService.transfer` (`top_up` with key `topup:{key}`, or `pull_back` with key `pullback:{key}`; initiator parent) plus `bumpRev`
  - returns `{ entryId, parentBalanceHalalas, summary }`
  - after commit: `summaryChanged('top_up' | 'pull_back')`, and push `allowance.topUp` or `allowance.pullBack` to the child

  Add `POST /allowance/children/:childId/top-ups` and `/pull-backs` with `@IdempotencyKey()` in `allowance.controller.ts`
- [X] T141 [US6] Implement `getCard`, `pause` and `resume` in `../chat-app-backend/src/modules/cards/cards.service.ts`, and create `CardsController` in `../chat-app-backend/src/modules/cards/cards.controller.ts` (class `JwtAuthGuard`) with `GET /cards/children/:childId`, `GET /cards/me`, `POST /cards/children/:childId/pause` and `/resume`. After commit:
  - `summaryChanged('card_paused' | 'card_resumed')`
  - push `allowance.cardPaused` or `allowance.cardResumed` to the child
  - enqueue the BullMQ job `card-sync:{cardId}:{op}`, which calls `freezeCard` / `unfreezeCard` with retries. Its processor lives in `../chat-app-backend/src/modules/cards/card-sync.processor.ts`, with the queue registered in `cards.module.ts`
- [X] T142 [P] [US6] Add the `allowance.topUp`, `allowance.pullBack`, `allowance.cardPaused` and `allowance.cardResumed` templates (ar/en) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`

### Flutter implementation for User Story 6

- [X] T143 [US6] Add `getMyWallet`, `topUp(childId, amount, idempotencyKey)`, `pullBack(...)`, `getChildCard`, `pauseCard` and `resumeCard` to `lib/features/family_allowance/data/datasources/allowance_remote_data_source.dart`, and the matching methods to `AllowanceRepository` and `allowance_repository_impl.dart`. The implementation upserts `parent_wallet` and the returned summary
- [X] T144 [US6] Create `ParentWalletCubit` and its state in `lib/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart`. It watches `parent_wallet`, and refreshes `GET /wallet/me` on start, on resume and after every money move
- [X] T145 [US6] Replace the mock balance in `lib/features/payment/presentation/pages/wallet_home_screen.dart` with `ParentWalletCubit` (FR-026). Show the real balance with `money_text`, and `last_updated_label` when offline. Leave the other mock sections (send, receive, add money) unchanged
- [X] T146 [US6] Extend `ChildDetailCubit` in `lib/features/family_allowance/presentation/bloc/child_detail_cubit.dart` with `topUp`, `pullBack` (client-side check that the amount is ≤ the balance), `pauseCard` and `resumeCard`. Each runs behind `BiometricGateService`, with a uuid v4 `Idempotency-Key` created once per intent and reused on retry
- [X] T147 [US6] Add a top-up / pull-back sheet in `lib/features/family_allowance/presentation/widgets/money_action_sheet.dart`, using `amount_input`. Add both actions and a pause/resume control with a confirmation to `lib/features/family_allowance/presentation/pages/parent/child_detail_page.dart`
- [X] T148 [P] [US6] Add the US6 strings to `assets/translations/en.json` and `assets/translations/ar.json`

**Checkpoint**: The parent can fund a child, so US2 can be tested manually from the app. **The MVP is US1 + US2 + US6.**

---

## Phase 6: User Story 3 - Monthly allowance is paid automatically (Priority: P2)

**Goal**: On the payout day, by 07:00 Riyadh, the allowance moves from the parent's wallet to the child once per calendar month. When the wallet is short, the payout fails, the parent is told, and "Pay now" is available. The day before, the parent gets a reminder if the wallet is too low.

**Independent Test**: Set today as a child's payout day and run the payout (`POST /dev/allowance/jobs/payouts/run` with `asOf`). Check both balances and both notifications. Repeat with too little in the parent's wallet, then use "Pay now".

### Tests for User Story 3

- [X] T149 [P] [US3] Write `../chat-app-backend/src/modules/allowance/payouts.service.spec.ts`:
  - US3-1: paid, and both parent and child notified
  - US3-2: insufficient funds → a `failed` row, no entry, and a `payoutFailed` push
  - a system error on any attempt but the last → the job throws for retry, with no `failed` row and no insufficient-funds message
  - the last same-morning retry fails with a system error → a `failed` row with `SERVICE_UNAVAILABLE`, a `payoutFailed` push with the service-unavailable text, and the ops alert `PAYOUT_SYSTEM_FAILURE`. Pay now still works on it
  - turning an allowance back on (0 → above 0) after this month's payout day → no payout this month; the first payout is next month
  - a second run in the same month does nothing (FR-034)
  - payout-day changes, earlier or later in the month → no double payout and no skipped month
  - day 31 in a 30-day month → paid on the last day
  - set up after today's payout time → first payout next month
  - Pay now → `paid_late` exactly once, even on a double tap
  - `PAYOUT_NOT_PAYABLE` after the next payout date, or when already paid
  - US3-7 carry-over
- [X] T150 [P] [US3] Write `../chat-app-backend/src/modules/allowance/payout-reminders.spec.ts`: only parents whose wallet is below the total due tomorrow get a reminder, at most once per day (`SET NX`)
- [X] T151 [US3] Add a US3 block to `../chat-app-backend/test/allowance.e2e-spec.ts`: run `/dev/allowance/jobs/payouts/run` with `asOf`; a second run returns `processed: 0`; with insufficient funds the payout fails, and after funding the parent, `POST .../payouts/:payoutId/pay` succeeds
- [X] T152 [P] [US3] Add `payNow` tests to `test/features/family_allowance/presentation/bloc/child_detail_cubit_test.dart`: it goes through the biometric check, and `PAYOUT_NOT_PAYABLE` and `INSUFFICIENT_FUNDS` are mapped

### Backend implementation for User Story 3

- [X] T153 [US3] Implement `PayoutsService` in `../chat-app-backend/src/modules/allowance/payouts.service.ts`:
  - `findDue(asOf)` applies the research R14 rules: `monthlyAmount > 0`, month ≥ `payoutsActiveFromMonth`, today ≥ `effectivePayoutDate`, and no row yet for that month
  - `payOne(childId, month)` runs one transaction: insert the `allowance_payouts` row and the `allowance_payout` entry `payout:{childId}:{YYYY-MM}`, then `bumpRev`. `INSUFFICIENT_FUNDS` → a `failed` row with `failureReason`; other errors are rethrown
  - `payNow(actor, childId, payoutId)` reuses the same idempotency key and sets `paid_late`
  - `markSystemFailed(childId, month)` writes a `failed` row with `failureReason: 'SERVICE_UNAVAILABLE'` and no ledger entry, and pushes `allowance.payoutFailed` with that reason. Pay now works on it like any failed payout
  - `runReminders(asOf)` uses Redis `allowance:reminder:{parentId}:{date}` with `SET NX EX 172800`
  - after commit: events and pushes
- [X] T154 [US3] Create `AllowanceSchedulerProcessor` in `../chat-app-backend/src/modules/allowance/allowance-scheduler.processor.ts` on queue `allowance-scheduler`, registered with `BullModule.registerQueue` in `allowance.module.ts`:
  - `onModuleInit` calls `upsertJobScheduler` for `allowance-payout-daily` (`0 6 * * *`) and `allowance-payout-reminder` (`0 18 * * *`), both with `tz: 'Asia/Riyadh'`
  - the daily job fans out `payout` jobs with `jobId: payout:{childId}:{YYYY-MM}`, `attempts: 6` and exponential backoff starting at 2 min
  - when the last attempt of a `payout` job fails (`attemptsMade === attempts` in the worker's `failed` handler), it calls `PayoutsService.markSystemFailed` and raises the ops alert `PAYOUT_SYSTEM_FAILURE` through `OpsAlertService`. If `markSystemFailed` also fails, the alert still goes out (spec edge case, SC-006)
- [X] T155 [US3] Add `POST /allowance/children/:childId/payouts/:payoutId/pay` to `../chat-app-backend/src/modules/allowance/allowance.controller.ts`
- [X] T156 [US3] Create `AllowanceDevController` with `POST /dev/allowance/jobs/:job/run` in `../chat-app-backend/src/modules/allowance/dev/allowance-dev.controller.ts` (`JwtAuthGuard`, `NonProductionGuard`, `AdminKeyGuard`). It handles `payouts` and `reminders` with an optional ISO `asOf`, touches only the actor's own family, and returns `{ processed }`. Create `AllowanceDevModule` and register it for non-production only
- [X] T157 [P] [US3] Add the `allowance.payoutPaid` (child and parent), `allowance.payoutFailed` (two variants by `reason`: insufficient funds, or a problem on Ciro's side that never mentions funds) and `allowance.payoutReminder` templates (ar/en) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`

### Flutter implementation for User Story 3

- [X] T158 [US3] Add `payNow(childId, payoutId)` to `allowance_remote_data_source.dart` and the repository, and `ChildDetailCubit.payNow` behind the biometric check. Create `lib/features/family_allowance/presentation/widgets/pay_now_banner.dart`, shown from `summary.failedPayout`, with text that matches `failedPayout.failureReason`, on `lib/features/family_allowance/presentation/pages/parent/child_detail_page.dart`
- [X] T159 [US3] Route `allowance.payoutFailed` and `allowance.payoutReminder` taps to `/wallet/children/:childId` in `lib/core/services/push_notification_service.dart`
- [X] T160 [US3] Add "Run job" actions (payouts and reminders, with an optional as-of date) to `allowance_dev_remote_data_source.dart`, `allowance_simulator_cubit.dart` and `lib/features/family_allowance/presentation/pages/dev/allowance_simulator_page.dart`
- [X] T161 [P] [US3] Add the US3 strings (Pay now banner for both failure reasons, payout activity rows) to `assets/translations/en.json` and `assets/translations/ar.json`

**Checkpoint**: Payouts, failures, Pay now and reminders work and can be tested on their own.

---

## Phase 7: User Story 4 - Child checks their money on phone and watch (Priority: P2)

**Goal**: The child sees available today, left of this month's allowance, the balance and their transactions (declined ones with the reason) on the iPhone and the Apple Watch, plus a complication. Figures stay fresh without polling, and offline views show when they were last updated.

**Independent Test**: With a seeded child, compare the three figures and the transaction list on the phone and the watch with the expected values. Make a simulated purchase and check that both screens update within 5 s and that the complication updates. With no connection, the last known figures show with their update time (quickstart §3 step 5, §4).

### Tests for User Story 4

- [X] T162 [P] [US4] Add to `../chat-app-backend/src/modules/auth/auth.service.spec.ts`:
  - `createDeviceSession` for a linked child returns tokens with `sid` and revokes the previous watch session
  - a non-child gets `403 WATCH_REQUIRES_LINKED_CHILD`
  - refreshing with an `sid` rotates the hash within that session
  - reusing an old token → `401 Refresh token revoked`
  - the legacy refresh path is unchanged
  - newly minted refresh tokens carry `typ: 'refresh'`
  - `JwtStrategy` rejects a `typ: 'refresh'` token used as a bearer token
  - creating a new watch session and `revokeDeviceSession` both delete that user's `apns-watch` device tokens
  - the linked-child check reads `family_links` directly, and `AuthModule` does not import `FamilyCoreModule`
- [X] T163 [P] [US4] Write `../chat-app-backend/src/modules/notifications/apns-watch.client.spec.ts`:
  - the ES256 provider token is cached for at most 50 min
  - requests carry `apns-push-type: background`, `apns-priority: 5` and the topic from env
  - `410` or `400 BadDeviceToken` → the token row is deleted
  - with no env set, the client is disabled and logs one warning
- [X] T164 [P] [US4] Add to `test/features/family_allowance/presentation/bloc/child_allowance_cubit_test.dart`: figures come from the cache; offline → cached figures with `lastUpdated`; a socket update with `rev` ≤ the stored one is ignored; transactions page with `loadMore`
- [X] T165 [P] [US4] Write `test/core/services/watch_session_service_test.dart` with a mocked MethodChannel:
  - tokens are minted only when the role is child, the watch is paired and the app is installed, and `watchSessionMintedAt` is not set in `SharedPreferences`
  - `onWatchRequestedTokens` for a non-child → `clear`
  - `revokeAndClear` calls `DELETE /auth/device-sessions/watch` with a 3 s timeout, then `clear`, then deletes the flag

### Backend implementation for User Story 4 (watch session + APNs)

- [X] T166 [P] [US4] Create the `AuthSession` schema (data-model §1.10, partial unique active `{ userId, deviceType }`) in `../chat-app-backend/src/modules/auth/schemas/auth-session.schema.ts` and `AuthSessionsRepository` in `../chat-app-backend/src/modules/auth/auth-sessions.repository.ts`
- [X] T167 [US4] Add per-device sessions to `../chat-app-backend/src/modules/auth/auth.service.ts` (research R8):
  - `createDeviceSession(userId, 'watch')` requires an active `family_links` row with `childUserId = userId`, read through the model registered in T168 rather than `FamilyAccessService`. It revokes any previous watch session with reason `replaced`
  - `revokeDeviceSession(userId, reason)` revokes the session and deletes the user's `apns-watch` device tokens. Add `deleteByUserAndPlatform` to `../chat-app-backend/src/modules/notifications/device-tokens.repository.ts`
  - in `refreshTokens`, a token with `sid` is checked against that session's SHA-256 hash and rotated, using the same two 401 messages
  - `generateAuthResponse` adds `typ: 'refresh'` to every newly minted refresh token
- [X] T168 [US4] Add `POST /auth/device-sessions` (DTO `{ deviceType: 'watch' }`) and `DELETE /auth/device-sessions/watch` (`204`, idempotent) to `../chat-app-backend/src/modules/auth/auth.controller.ts`. Reject `typ === 'refresh'` in `../chat-app-backend/src/modules/auth/strategies/jwt.strategy.ts`. In `auth.module.ts`, register the `FamilyLink` schema (from `family-core/schemas/`) with `MongooseModule.forFeature`. Do **not** import `FamilyCoreModule`: it imports `ChatModule`, which already imports `AuthModule`, so that import would create a module cycle (plan Complexity Tracking #6)
- [X] T169 [US4] Implement `ApnsWatchClient` in `../chat-app-backend/src/modules/notifications/apns-watch.client.ts`. It uses Node `http2` to reach `api.push.apple.com` or `api.sandbox.push.apple.com` (from `APNS_ENV`), signs an ES256 provider JWT with `JwtService` from the `APNS_*` env, and is disabled with one warning when that env is unset
- [X] T170 [US4] Route `apns-watch` tokens in `PushService.sendToUser` to `ApnsWatchClient`, in `../chat-app-backend/src/modules/notifications/push.service.ts`. Add `sendWatchRefresh(childUserId, rev)`:
  - background payload `{ aps: { 'content-available': 1 }, type: 'allowance.changed', childId, rev }`
  - an in-memory debounce of 2 s per child

  Call it from `../chat-app-backend/src/modules/family-core/allowance-events.service.ts` on every child `allowanceUpdated`, every `allowanceRequestResolved`, and every push aimed at the child

### Flutter implementation for User Story 4 (phone)

- [X] T171 [US4] Add `getMyTransactions(cursor)` and `getChildTransactions(childId, cursor)` to `allowance_remote_data_source.dart` and the repository. Upsert the rows into `allowance_transactions`
- [X] T172 [US4] Extend `ChildAllowanceCubit` in `lib/features/family_allowance/presentation/bloc/child_allowance_cubit.dart` with: figures from `child_self`, a transactions stream with `loadMore`, `lastUpdated`, an offline flag, and a refresh on resume
- [X] T173 [P] [US4] Create two widgets in `lib/features/family_allowance/presentation/widgets/`, reusing the `WalletBalanceCard` and `WalletTransactionTile` visuals:
  - `allowance_figures_card.dart`: available today shown largest, then left this month and the balance, plus the reset time from `nextDay.startsAt` in device-local time (edge case: child in another time zone)
  - `activity_tile.dart`: kind icon, merchant, amount signed by direction, time, `decline_reason_text`, and the note
- [X] T174 [US4] Update `lib/features/family_allowance/presentation/pages/child/child_allowance_home_page.dart`: the figures card at the top, `last_updated_label`, the card status, the limits section from US1, and recent activity with "See all"
- [X] T175 [US4] Build `ChildTransactionsPage` (child view) in `lib/features/family_allowance/presentation/pages/child/child_transactions_page.dart` with pagination, and add the route `/wallet/allowance/transactions` in `lib/core/routing/app_router.dart`

### Phone ⇄ watch handoff for User Story 4

- [X] T176 [US4] Create `ios/Runner/WatchSessionBridge.swift`, a `FlutterPlugin` on channel `ciro/watch_session` that owns `WCSession.default` (contracts/watch-connectivity.md §1–2):
  - `getState`
  - `sendTokens` → `updateApplicationContext({ v: 1, kind: 'tokens', …, issuedAt })`
  - `clear`
  - `sendRefreshHint`
  - forwards the watch's `requestTokens` message as `onWatchRequestedTokens`, and state changes as `onWatchStateChanged`

  Register it in `ios/Runner/AppDelegate.swift` with `WatchSessionBridge.register(with: self.registrar(forPlugin: "WatchSessionBridge")!)`
- [X] T177 [P] [US4] Add a no-op handler for channel `ciro/watch_session` that returns `isSupported: false` in `android/app/src/main/kotlin/com/example/ciro_chat_app/MainActivity.kt`
- [X] T178 [US4] Implement `WatchSessionService` (`@lazySingleton`) in `lib/core/services/watch_session_service.dart`:
  - `ensureWatchSession()` mints tokens through `POST /auth/device-sessions` and calls `sendTokens` with `AppConstants.apiBaseUrl`
  - the `watchSessionMintedAt` flag is kept in `SharedPreferences`, because it is a flag, not a credential (constitution III)
  - handlers for both native callbacks
  - `sendRefreshHint(childId, rev)`
  - `revokeAndClear()`: best-effort `DELETE` with a 3 s timeout, then `clear`, then delete the flag
- [X] T179 [US4] Call `WatchSessionService.ensureWatchSession()` when the role becomes `child` (on app start and on `allowanceUpdated{linked}`), and `sendRefreshHint` on each child `allowanceUpdated`, in `lib/features/family_allowance/data/realtime/allowance_realtime_sync.dart`. Add `WatchSessionService.revokeAndClear()` to logout in `lib/features/auth/presentation/bloc/auth_cubit.dart`, right after `PushNotificationService.dispose()` (the second new V-A step, allowed by the amendment in T001)

### watchOS implementation for User Story 4

- [X] T180 [US4] Copy `../CiroWatch/` to `ios/CiroWatch/`, keeping `App/`, `Complication/`, `Resources/`, `Shared/` and `README.md`. Create `ios/CiroWatch/App/Networking/`, `ios/CiroWatch/App/Auth/`, `ios/CiroWatch/App/Push/` and `ios/CiroWatch/Tests/`
- [X] T181 [US4] **Manual, in the Xcode UI** (research R19, starter README): add the watch targets to `ios/Runner.xcodeproj`, then run `xcodebuild -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" -destination 'generic/platform=watchOS Simulator' build` and `flutter build ios --no-codesign`; both must pass:
  - **CiroWatch Watch App**: `com.cirochat.zooz.chinaparts.watchkitapp`, watchOS 10.0
  - **CiroComplication**: a widget extension embedded in the watch app
  - App Group `group.com.cirochat.zooz.chinaparts.watch` on both targets
  - Push Notifications and Background Modes → Remote notifications on the watch app
  - watch xcconfigs `#include "../Flutter/Generated.xcconfig"` so versions match Runner
  - Runner embeds the watch app in "Embed Watch Content"
- [X] T182 [P] [US4] Rewrite `ios/CiroWatch/Shared/AllowanceModels.swift` per data-model §5:
  - `Int` halalas and the server figures (`availableTodayHalalas`, `leftThisMonthHalalas`, `balanceHalalas`, `effectiveDailyLimitHalalas`, `allowancePaidThisMonthHalalas`)
  - `CardStatus`, `Limits` and `NextDay`
  - `AllowanceRequest` with all six statuses, `approvedAmountHalalas` and `parentNote`
  - `AllowanceTransaction` with the contract kinds and `declineReason`
  - remove the client-side `remainingToday` and `adjusted(for:)`
  - format money with `fractionLength(2)`; compact notation only in the small complication slots
- [X] T183 [P] [US4] Update `ios/CiroWatch/Shared/SnapshotStore.swift`: use key `allowance.snapshot.v2`, ignore the v1 snapshot, and add `clear()`
- [X] T184 [P] [US4] Create `ios/CiroWatch/App/Auth/KeychainTokenStore.swift`. Service `com.cirochat.zooz.chinaparts.watch.auth`; accounts `accessToken`, `refreshToken`, `userId`, `apiBaseUrl` and `issuedAt`; accessibility `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`
- [X] T185 [US4] Create the `TokenRefresher` actor in `ios/CiroWatch/App/Networking/TokenRefresher.swift`:
  - only one refresh is in flight at a time
  - it calls `POST /auth/refresh`
  - only `Refresh token revoked` and `Invalid or expired refresh token` clear the Keychain and signal signed-out
  - any other failure retries with backoff from 2 s to 60 s
- [X] T186 [US4] Create `ios/CiroWatch/App/Networking/APIClient.swift` (URLSession async/await):
  - base URL from the Keychain
  - headers `Authorization`, `Accept: application/json` and `ngrok-skip-browser-warning: true`
  - unwraps the `{ success, data }` envelope; the error envelope becomes `APIError(code:)`
  - a 401 triggers one refresh and one retry
  - offline is detected from `URLError` codes
- [X] T187 [US4] Update the `AllowanceService` protocol in `ios/CiroWatch/App/AllowanceService.swift` to `fetchSummary`, `fetchTransactions`, `requestMore(amountHalalas:reason:)`, `cancelRequest(id:)` and `registerPushToken(_:locale:)`. Keep `MockAllowanceService` for previews and tests. Implement `ios/CiroWatch/App/Networking/APIAllowanceService.swift` against the endpoints in contracts/watch-connectivity.md §4
- [X] T188 [US4] Create `ios/CiroWatch/App/Auth/PhoneSessionReceiver.swift`, a `WCSessionDelegate`:
  - `tokens` with a newer `issuedAt` → save to the Keychain, refresh, and register for remote notifications
  - `clear` → wipe the Keychain and the snapshot, reload the complication, and show signed-out
  - `refreshHint` with a newer `rev` → refresh
  - when the app opens without tokens, send `{ type: 'requestTokens' }`
- [X] T189 [US4] Update `ios/CiroWatch/App/AllowanceStore.swift`:
  - state `signedOut | loading | loaded | offline`
  - `lastUpdated` from `summary.updatedAt`, with snapshot persistence
  - `refresh()` reports whether the content changed
  - a 15 s refresh loop inside `#if DEBUG`, only while on screen and only when push is not registered (research R9)
- [X] T190 [US4] Update `ios/CiroWatch/App/Views/HomeView.swift`: three figures with 2 decimals, the card status, "Updated …" when offline (FR-074), and the reset time. Update `TransactionsView.swift` for the contract kinds and localized decline reasons. Create `ios/CiroWatch/App/Views/SignedOutView.swift` ("Open Ciro on your iPhone")
- [X] T191 [US4] Create `ios/CiroWatch/App/Push/WatchAppDelegate.swift` and attach it with `@WKApplicationDelegateAdaptor` in `ios/CiroWatch/App/CiroWatchApp.swift`:
  - once tokens exist, register for remote notifications
  - `didRegisterForRemoteNotificationsWithDeviceToken` → hex token → `POST /auth/device-token { platform: 'apns-watch', locale }`
  - `didReceiveRemoteNotification`:
    - call `store.refresh()`
    - call `WidgetCenter.shared.reloadTimelines(ofKind: "AllowanceComplication")` only when the content changed
    - complete with `.newData` or `.noData`
  - `scenePhase == .active` → refresh
- [X] T192 [US4] Update `ios/CiroWatch/Complication/CiroComplication.swift`: build entries from the v2 snapshot with `availableTodayHalalas`, add a second entry at `nextDay.startsAt` with `nextDay.availableTodayHalalas` (FR-091, no network needed), support 4 families, and show a placeholder when signed out
- [X] T193 [P] [US4] Add the new keys (figures, last updated, signed out, card statuses, decline reasons, activity kinds) to `ios/CiroWatch/Resources/en.lproj/Localizable.strings` and `ios/CiroWatch/Resources/ar.lproj/Localizable.strings`, and check both files with `plutil -lint`
- [X] T194 [US4] Add the XCTest target `CiroWatch Watch AppTests` with these files in `ios/CiroWatch/Tests/`:
  - `AllowanceModelsDecodingTests.swift`: the envelope, nulls and unknown enum values
  - `MoneyFormattingTests.swift`: 2 decimals in en and ar
  - `TokenRefresherTests.swift`: coalescing, revocation clears the Keychain, transient errors retry

**Checkpoint**: The child's phone and watch show live figures, and the complication resets at midnight. Logging out on the phone signs the watch out.

---

## Phase 8: User Story 5 - Child asks for more money and the parent answers (Priority: P2)

**Goal**: The child sends one request at a time from the phone or the watch, with no typing on the watch. The parent approves the full amount, a smaller amount or declines, with an optional note, including from an actionable notification. Approval moves the money and raises today's limit, for today only.

**Independent Test**: From a seeded child's watch, with the phone's Bluetooth off, send a request. Approve it from the parent's notification. Check the balance, the effective daily limit and the notifications. Repeat for a partial approval and a decline (quickstart §2 US5 block, §4 step 5).

### Tests for User Story 5

- [X] T195 [P] [US5] Write `../chat-app-backend/src/modules/allowance-requests/allowance-requests.service.spec.ts`:
  - create; a second request → `409 REQUEST_ALREADY_PENDING` with `data.pending`
  - only the owner can cancel
  - approve full → `approved`; approve partial (0 < x < amount) → `partially_approved`; anything else → `400 APPROVED_AMOUNT_INVALID`
  - `INSUFFICIENT_FUNDS` leaves the request pending
  - a second answer → `409 REQUEST_ALREADY_RESOLVED` with the current request
  - decline with a note of up to 140 characters
  - the boost goes to the Riyadh day of the approval (approval after midnight)
  - approving while the card is paused succeeds
  - expiry → `expired` and the child is notified
  - `exceedsPerPurchaseMax` is set correctly
- [X] T196 [US5] Add a US5 block to `../chat-app-backend/test/allowance.e2e-spec.ts`:
  - US5-1..8
  - US5-3: the effective limit is 9000 after approving 5000 with a daily limit of 4000
  - two concurrent approvals → exactly one `200` and one `409`
  - the next Ciro day resets the boost (`asOf`)
  - a request push is sent even with purchase notifications off
- [X] T197 [P] [US5] Write `test/features/family_allowance/presentation/bloc/request_money_cubit_test.dart` (send; offline → not queued, with the offline message; `REQUEST_ALREADY_PENDING` → shows the pending request; cancel) and `requests_inbox_cubit_test.dart` (approve full, partial or decline with a note of up to 140; biometric check; 409 already resolved → shows the current state; insufficient funds → stays pending with a message)
- [X] T198 [P] [US5] Write `test/core/services/notification_action_service_test.dart`:
  - on cold start, `takePendingActions` runs once after auth
  - `APPROVE_FULL` uses the cached amount, or loads the pending list first
  - `DECLINE`
  - a 409 opens the request sheet
  - no second biometric prompt

### Backend implementation for User Story 5

- [X] T199 [P] [US5] Create DTOs in `../chat-app-backend/src/modules/allowance-requests/dto/`:
  - `create-allowance-request.dto.ts`: `amountHalalas` 1..`ALLOWANCE_MAX_REQUEST_HALALAS`, `reason` ∈ food/transport/school/other, `source` ∈ phone/watch
  - `approve-request.dto.ts`: `amountHalalas`, plus an optional `note` of at most 140 characters
  - `decline-request.dto.ts`: an optional `note` of at most 140 characters
  - `list-requests.query.ts`: `status` (pending|resolved), `cursor` and `limit`
- [X] T200 [US5] In `../chat-app-backend/src/common/filters/global-exception.filter.ts`, forward an optional `data` field from the exception response into the error envelope. This is needed for `data.pending` and for the current request in 409s. Leave the output unchanged when `data` is absent
- [X] T201 [US5] Implement `AllowanceRequestsService` in `../chat-app-backend/src/modules/allowance-requests/allowance-requests.service.ts`:
  - `create`:
    - inserts the request; the partial unique index's duplicate-key error maps to `REQUEST_ALREADY_PENDING` with the pending request
    - sets `expiresAt = +24h`
    - enqueues the delayed job `request-expire:{id}` on `allowance-scheduler`
    - calls `bumpRev`
  - `listMine`, `cancel` and `listForParent(status)`
  - `approve`, in one transaction:
    - `findOneAndUpdate({ _id, status: 'pending' })`
    - the `request_approval` entry `request:{id}`
    - an upsert with `$inc` on `daily_limit_boosts` for `riyadhDate(now)`, pushing the `requestId`
    - `bumpRev`

    On `INSUFFICIENT_FUNDS` the transaction aborts and the request stays pending
  - `decline`, `expire(id)` and `expireOverdue(asOf)`
  - after commit:
    - `requestCreated` → socket event to the parent, plus push
    - `requestResolved` → socket event to the child and the parent, plus push
    - for approvals, `summaryChanged('request_approved')`
- [X] T202 [US5] Create `AllowanceRequestsController` in `../chat-app-backend/src/modules/allowance-requests/allowance-requests.controller.ts` with every `/allowance-requests` route from contracts/rest-api.md, class `JwtAuthGuard`, and `ThrottlerGuard` on create. Create `AllowanceRequestsModule` in `../chat-app-backend/src/modules/allowance-requests/allowance-requests.module.ts`, which registers the `allowance-scheduler` queue as a producer, and register it in `src/app.module.ts`
- [X] T203 [US5] In `../chat-app-backend/src/modules/allowance/allowance-scheduler.processor.ts`, add the `allowance-request-expiry-sweep` scheduler (`*/10 * * * *`, Asia/Riyadh) and handle the `request-expire` and sweep jobs; `AllowanceModule` imports `AllowanceRequestsModule`. Add the `request-expiry` job to `../chat-app-backend/src/modules/allowance/dev/allowance-dev.controller.ts`
- [X] T204 [P] [US5] Add three templates (ar/en) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`. `requestCreated` is sent whatever `purchaseNotifications` says (FR-053):
  - `allowance.requestCreated`: to the parent, with `apnsCategory: 'ALLOWANCE_REQUEST'` and data `requestId` and `childId`
  - `allowance.requestResolved`
  - `allowance.requestExpired`

### Flutter implementation for User Story 5

- [X] T205 [P] [US5] Create `AllowanceRequestsRemoteDataSource` in `lib/features/family_allowance/data/datasources/allowance_requests_remote_data_source.dart` with `create`, `listMine`, `cancel`, `listForParent(status)`, `approve(id, amount, note)` and `decline(id, note)`
- [X] T206 [US5] Create the `AllowanceRequestsRepository` interface in `lib/features/family_allowance/domain/repositories/allowance_requests_repository.dart` and its implementation in `lib/features/family_allowance/data/repositories/allowance_requests_repository_impl.dart`. The implementation upserts into `allowance_requests` and exposes `watchPendingRequests` and `watchMyRequests`
- [X] T207 [US5] Handle `allowanceRequestCreated` and `allowanceRequestResolved` in `lib/features/family_allowance/data/realtime/allowance_realtime_sync.dart`, upserting the request rows through the rev guard
- [X] T208 [US5] Create `RequestMoneyCubit` and its state (child) in `lib/features/family_allowance/presentation/bloc/request_money_cubit.dart`:
  - amount from the presets or `amount_input`, plus a reason
  - online only: when offline, show "can't send" and never queue (FR-073)
  - `REQUEST_ALREADY_PENDING` → show the pending request
  - cancel
- [X] T209 [US5] Create `RequestsInboxCubit` and its state (parent) in `lib/features/family_allowance/presentation/bloc/requests_inbox_cubit.dart`:
  - watch the pending requests and load pending and resolved lists
  - approve full, approve partial or decline, each with a note of up to 140 characters and behind `BiometricGateService`
  - a 409 already-resolved shows the current state
  - `INSUFFICIENT_FUNDS` keeps the request pending, with a message
- [X] T210 [P] [US5] Create `lib/features/family_allowance/presentation/widgets/request_status_chip.dart`, covering all six statuses, the approved amount and the note
- [X] T211 [US5] Build `RequestMoneyPage` in `lib/features/family_allowance/presentation/pages/child/request_money_page.dart`:
  - presets 5/10/20/50 plus `amount_input`
  - reason chips: food, transport, school, other
  - send
  - when a request is pending, a view with a cancel action

  Add the route `/wallet/allowance/request`, and show the pending or last-resolved `request_status_chip` on `child_allowance_home_page.dart`
- [X] T212 [US5] Build `RequestsInboxPage` (`lib/features/family_allowance/presentation/pages/parent/requests_inbox_page.dart`) and `RequestSheet` (`lib/features/family_allowance/presentation/pages/parent/request_sheet.dart`):
  - the sheet offers Approve full, Approve another amount (0 < x < requested) and Decline
  - a note field with a 140-character counter
  - a warning when `exceedsPerPurchaseMax` is set
  - an already-answered state

  Add the routes `/wallet/children/requests` and `/wallet/children/requests/:requestId`. Add a pending badge to `children_section.dart` and the pending request to `child_detail_page.dart`
- [X] T213 [US5] Create `ios/Runner/NotificationActionBridge.swift`:
  - registers the `ALLOWANCE_REQUEST` category with localized `APPROVE_FULL` and `DECLINE` actions, both `[.authenticationRequired, .foreground]`
  - buffers `{ actionId, requestId, childId }`
  - exposes channel `ciro/notification_actions` with `takePendingActions` and `onAction`

  Override `userNotificationCenter(_:didReceive:withCompletionHandler:)` in `ios/Runner/AppDelegate.swift` and call `super` afterwards. Add a no-op `ciro/notification_actions` handler returning `[]` to `android/app/src/main/kotlin/com/example/ciro_chat_app/MainActivity.kt`. Android notifications have no action buttons; there, the tap opens the request sheet (T215), which meets spec FR-053 for Android
- [X] T214 [US5] Implement `NotificationActionService` (`@lazySingleton`) in `lib/core/services/notification_action_service.dart`:
  - `takePendingActions` once, after auth is verified
  - an `onAction` listener
  - approve full or decline through `AllowanceRequestsRepository`, without a second biometric prompt
  - on a 409, open `/wallet/children/requests/:requestId`

  Start it from `lib/features/auth/presentation/bloc/auth_cubit.dart` after auth
- [X] T215 [US5] Route `allowance.requestCreated` taps to `/wallet/children/requests/:requestId` (2 taps, SC-003; this is also the Android path for FR-053) in `lib/core/services/push_notification_service.dart`
- [X] T216 [P] [US5] Add the US5 strings (request form, reasons, inbox, sheet, warnings, statuses) to `assets/translations/en.json` and `assets/translations/ar.json`

### watchOS implementation for User Story 5

- [X] T217 [US5] Update `ios/CiroWatch/App/Views/RequestMoreFlow.swift`:
  - preset chips 5/10/20/50 plus fine adjustment with the Digital Crown
  - the maximum comes from `summary.limits.maxRequestHalalas`, replacing the hard-coded 500
  - a reason picker with no typing
  - send → `requestMore`; offline → "Can't send without a connection", never queued (FR-073)
  - `REQUEST_ALREADY_PENDING` → show the pending request
  - allowed while the card is paused
  - cancel the pending request
- [X] T218 [US5] Add a request status chip to `ios/CiroWatch/App/Views/HomeView.swift` for the pending or last-resolved request (approved amount, note, expired, cancelled). Add its strings to both `ios/CiroWatch/Resources/*.lproj/Localizable.strings`

**Checkpoint**: Requests work from the phone, the watch and the parent's actionable notification.

---

## Phase 9: User Story 7 - Parent monitors spending and gets purchase notifications (Priority: P3)

**Goal**: For each child, the parent sees the balance, spent today, spent this month, available today, the card status, the pending request and the full transaction list. They get a notification for each purchase, which they can turn off per child; request notifications are always sent.

**Independent Test**: Make approved and declined purchases for two children and check the per-child figures and lists. Turn purchase notifications off for one child and confirm that only the other child's purchases notify.

### Tests for User Story 7

- [X] T219 [US7] Add a US7 block to `../chat-app-backend/test/allowance.e2e-spec.ts` with a spied `PushService`:
  - notifications on → the parent gets a push for approved and declined purchases
  - notifications off → no push, but the row is still in the activity list
  - a request still notifies the parent (US7-5)
- [X] T220 [P] [US7] Add tests to `test/features/family_allowance/presentation/bloc/child_detail_cubit_test.dart`: the figures update from the summary stream (balance, spent today, spent this month, available today), and transactions page correctly

### Backend implementation for User Story 7

- [X] T221 [US7] Add the `allowance.purchase` template (approved and declined variants, with amount, merchant and result) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`. Send it to the parent after each authorization from `../chat-app-backend/src/modules/cards/card-authorization.service.ts`, only when `settings.purchaseNotifications` is true (FR-081)

### Flutter implementation for User Story 7

- [X] T222 [US7] Extend `ChildDetailCubit` in `lib/features/family_allowance/presentation/bloc/child_detail_cubit.dart` with the full summary figures (FR-080) and a transactions stream with `loadMore` (`getChildTransactions`)
- [X] T223 [US7] Update `lib/features/family_allowance/presentation/pages/parent/child_detail_page.dart` with:
  - a figures grid: balance, spent today, spent this month, available today
  - the card status
  - a pending-request card that opens the request sheet
  - recent activity with "See all"
- [X] T224 [US7] Build `ChildTransactionsPage` (parent view) in `lib/features/family_allowance/presentation/pages/parent/child_transactions_page.dart` and add the route `/wallet/children/:childId/transactions`. The list includes declined purchases with reasons, failed payouts, top-ups, pull-backs and request outcomes
- [X] T225 [US7] Route `allowance.purchase` taps, and any other parent `allowance.*` tap that carries a `childId`, to `/wallet/children/:childId` in `lib/core/services/push_notification_service.dart`
- [X] T226 [P] [US7] Add the US7 strings to `assets/translations/en.json` and `assets/translations/ar.json`

**Checkpoint**: Parent oversight is complete, and per-child notification preferences are honoured.

---

## Phase 10: User Story 8 - Parent unlinks a child (Priority: P3)

**Goal**: Unlinking moves the child's whole balance back to the parent and cancels any pending request in one action. It also deactivates the card, revokes the watch session and notifies the child. Every record is kept for audit.

**Independent Test**: Unlink a child who has a balance and a pending request. Check that the balance returns to the parent, the request is cancelled and purchases are declined. The child's app leaves the allowance view, and the child can be linked again.

### Tests for User Story 8

- [X] T227 [P] [US8] Add tests to `../chat-app-backend/src/modules/family/family.service.spec.ts`:
  - unlinking with a balance of 45.50 posts an `unlink_return` of 4550 to the parent; a zero balance posts no entry
  - the pending request is cancelled, the card becomes inactive, the child's own wallet is unfrozen, the watch session is revoked, and the child's `apns-watch` tokens are deleted after the final watch push
  - `handleAccountDeletion`: a child is unlinked with reason `child_account_deleted`; a parent with active children is refused
- [X] T228 [US8] Add a US8 block to `../chat-app-backend/test/allowance.e2e-spec.ts`:
  - US8-1..3
  - a purchase after unlinking → `CARD_INACTIVE`
  - a refund after unlinking goes to the former parent's wallet
  - the former parent gets `404` on child routes
  - the child can be relinked with a new code
  - every ledger entry is unchanged
- [X] T229 [P] [US8] Add tests to `test/features/family_allowance/data/realtime/allowance_realtime_sync_test.dart` (on `unlinked`, a child clears `child_self` and the role becomes `none`; a parent removes the child's rows) and to `child_detail_cubit_test.dart` (unlink goes through the biometric check)

### Backend implementation for User Story 8

- [X] T230 [US8] Implement `FamilyService.unlink(actor, childId)` in `../chat-app-backend/src/modules/family/family.service.ts`. One transaction does all of this:
  - link → `unlinked`, with `unlinkedAt` and `unlinkReason`
  - `unlink_return` entry `unlink:{linkId}` for the whole balance
  - pending request → `cancelled`
  - card → `inactive`
  - unfreeze the child's own `user_wallet`
  - revoke the watch session through `AuthSessionsRepository` (reason `unlinked`); `FamilyModule` imports `AuthModule`
  - `bumpRev`

  After commit:
  - enqueue `card-sync` terminate
  - send `allowanceUpdated{reason:'unlinked', summary:null}` to the child and the former parent
  - send `allowanceRequestResolved` (cancelled)
  - push `allowance.unlinked` to the child, plus a final watch refresh push, then delete the child's `apns-watch` tokens (`DeviceTokensRepository.deleteByUserAndPlatform`)

  Add `DELETE /family/children/:childId` to `family.controller.ts`, and the `handleAccountDeletion(userId)` hook for the future delete-account flow (research F10)
- [X] T231 [P] [US8] Add the `allowance.unlinked` template (ar/en) to `../chat-app-backend/src/modules/family-core/allowance-notification.templates.ts`

### Flutter and watch implementation for User Story 8

- [X] T232 [US8] Add `unlinkChild(childId)` to `family_remote_data_source.dart` and `FamilyRepository`, and `ChildDetailCubit.unlink` behind the biometric check. Add an "Unlink" action to `lib/features/family_allowance/presentation/pages/parent/child_detail_page.dart` with an explicit confirmation dialog that shows the balance that will return
- [X] T233 [US8] Handle `allowanceUpdated{unlinked}` in `lib/features/family_allowance/data/realtime/allowance_realtime_sync.dart` so that `/wallet` switches back to `WalletHomeScreen` (US8-2):
  - **child**: clear `child_self`, set the role to `none`, and call `WatchSessionService.clear`
  - **parent**: delete the child's row and its transactions and requests
- [X] T234 [US8] In `ios/CiroWatch/App/AllowanceStore.swift`, handle `404 NOT_A_LINKED_CHILD` or a revocation 401 by clearing the Keychain and the snapshot and showing `SignedOutView`
- [X] T235 [P] [US8] Add the US8 strings (unlink confirmation, result) to `assets/translations/en.json` and `assets/translations/ar.json`

**Checkpoint**: Every user story works on its own.

---

## Phase 11: Polish & Cross-Cutting Concerns

**Purpose**: Ledger reconciliation (FR-022), the Ciro Fuel wallet migration (FR-024/025, SC-011), load and security verification, the SC-010 usability check, and the release steps.

### Ledger reconciliation (FR-022, SC-005)

- [X] T236 Implement `ReconciliationService` in `../chat-app-backend/src/modules/wallet/reconciliation.service.ts`:
  - `run()`: for every account, compare the cached balance with Σcredit − Σdebit, aggregated over the `creditAccountId` and `debitAccountId` indexes
  - `registerCheck(name, fn)` lets other modules add checks whose results go into the same report
  - each run saves one `ReconciliationReport`
  - any difference raises the ops alert `LEDGER_MISMATCH` through `OpsAlertService` (spec FR-022)

  Export it from `WalletModule`. Add `SpendCounterService.reconcileDay(riyadhDate)` (rewrite and report drifted counters) to `../chat-app-backend/src/modules/family-core/spend-counter.service.ts`, and register it from `FamilyCoreModule.onModuleInit` with `registerCheck('spend-counters', …)`. Write `reconciliation.service.spec.ts`: a mismatch raises exactly one alert, and a clean run raises none
- [X] T237 Create `ReconciliationController` with `GET /admin/ledger/reconciliation?limit=10` in `../chat-app-backend/src/modules/wallet/reconciliation.controller.ts`, guarded by `AdminKeyGuard` only (plan Complexity Tracking #7)
- [X] T238 Create `ReconciliationProcessor` in `../chat-app-backend/src/modules/wallet/reconciliation.processor.ts` on its own queue, `ledger-maintenance`, registered with `BullModule.registerQueue` in `wallet.module.ts`. `onModuleInit` calls `upsertJobScheduler` for `ledger-reconciliation` (`0 3 * * *`, `tz: 'Asia/Riyadh'`), which runs `ReconciliationService.run()`. Add `POST /dev/wallet/reconciliation/run` to `../chat-app-backend/src/modules/wallet/dev/wallet-dev.controller.ts`, returning `{ reportId, status }`. This keeps the shared wallet's check independent of the allowance module (research R15)
- [X] T239 Write the SC-004 load test `../chat-app-backend/test/allowance-load.e2e-spec.ts`: 1,000 simulated purchases with random amounts and categories, including 100 pairs sent at once through `Promise.all`. Assert that no approval exceeds a limit or the balance, that spentToday never exceeds the effective limit, and that reconciliation reports `ok` afterwards. Record the p50 and p95 of the server-side authorization time in the test output and in `specs/026-kids-allowance-watch/checklists/validation.md`, and flag a p95 above 300 ms (plan Performance Goals). Timings against `MongoMemoryReplSet` are indicative only

### Ciro Fuel wallet → shared wallet (FR-024, FR-025, SC-011)

- [X] T240 Create `../chat-app-backend/src/scripts/migrate-fuel-wallets.ts` with the modes from research R16:
  - `--dry-run`: count and total
  - `--apply`: a `migration_opening` entry from `system:fuel_migration` per wallet with `balance > 0`, key `fuel-migration:{walletId}`
  - `--verify`: writes a JSON report and exits non-zero on any difference
  - `--retire-legacy`: only after a passing verify, renames `wallets` to `legacy_fuel_wallets_<YYYYMMDD>`

  Abort if any legacy balance is not an integer. Move the verify comparison into a pure function and test it in `migrate-fuel-wallets.spec.ts`. **Before running `--apply`, get the Fuel team to confirm that legacy balances are in halalas.**
- [X] T241 Delete `../chat-app-backend/src/modules/ciro-fuel/wallets/`, including its two failing specs, and remove `WalletsModule` from `../chat-app-backend/src/app.module.ts`. Use grep to confirm nothing else imports it

### Security, quality and release

- [X] T242 Add a security block to `../chat-app-backend/test/allowance.e2e-spec.ts` (quickstart §2). Each of these must be refused:
  - a stranger reading a child's summary → `404`
  - a child calling `PUT` on settings → `404`
  - `/dev/*` without `x-admin-key` → `401`
  - with `NODE_ENV=production`, the dev modules are not registered, so `/dev/*` → `404`
  - a refresh token used as a bearer token → `401`
  - with `LedgerHealthService` reporting unavailable, money routes → `503 LEDGER_UNAVAILABLE` and authorizations → `SERVICE_UNAVAILABLE`
- [X] T243 [P] Review every new Flutter screen in `lib/features/family_allowance/presentation/pages/` in Arabic (RTL) and at the largest text size, and fix any overflow, mirrored icons or digit formatting. Make sure no raw backend message is shown (constitution VII)
- [X] T244 [P] Check every `close()` in `lib/features/family_allowance/presentation/bloc/` and every page in `lib/features/family_allowance/presentation/pages/`. Timers, stream subscriptions, socket listeners, `MobileScannerController` and text controllers must all be cancelled or disposed (constitution V)
- [ ] T245 Run the full verification and fix every failure:
  - backend: `npm run lint && npm test && npm run test:e2e` in `../chat-app-backend`. The only failure allowed is the existing `cars.controller.spec.ts` one
  - Flutter: `flutter analyze && flutter test`
  - watch: `xcodebuild … -scheme "CiroWatch Watch App" … build` and `flutter build ios --no-codesign`
- [ ] T246 Run quickstart.md §2 to §5 end to end on a paired iPhone and Apple Watch. Record the SC-001, SC-002, SC-007 and SC-008 measurements and the reconciliation result in `specs/026-kids-allowance-watch/checklists/validation.md`. Measure SC-001 on the network the spec defines, with the child's phone app both in the foreground and in the background (socket off; plan Risk #11)
- [ ] T247 Run the SC-010 check before release: a short usability session with at least 10 child participants, with parental consent. Each child looks at the watch complication or the allowance home for 5 seconds or less, then says how much they can spend today. Record the script, the participants' age range and the result (target: at least 90% correct) in `specs/026-kids-allowance-watch/checklists/validation.md`
- [ ] T248 Schedule the production MongoDB replica-set cut-over (quickstart §6: backup, compose change, `rs.initiate`, then the `MONGODB_URI` secret with `replicaSet=rs0`) before the backend deploy. Record the window, the owner and the rollback steps in `specs/026-kids-allowance-watch/checklists/validation.md`

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)**: no dependencies. The constitution amendment (T001) must be merged before T073 and T179.
- **Foundational (Phase 2)**: depends on Setup and **blocks every user story**.
  - Backend order: wallet schemas → repositories → `LedgerHealthService` / `LedgerService` → `WalletService` → controllers and modules. Then family-core schemas → repositories → `FamilyAccessService`, `allowance-math`, `SpendCounterService` → `ChildSummaryService` → `ChatGateway.emitToUser` / `PushService.sendToUser` / templates → `AllowanceEventsService` → `FamilyCoreModule` → issuer interface → `CardsModule`.
  - Flutter order: `ServerFailure.code` → entities → models → local data source → API helper and socket listener lists → `AllowanceRealtimeSync` → wiring in `auth_cubit` → push handling → build_runner.
- **User stories (Phases 3–10)**: each depends on Foundational and on the story dependencies below.
- **Polish (Phase 11)**: reconciliation, the Fuel migration and the security block need only Foundational. The load test needs US2, the SC-010 usability check needs US4, and the full verification needs every story you plan to ship.

### User story dependencies

| Story | Depends on | Notes |
|---|---|---|
| US1 | Foundational | Creates links, settings, card issuance, role branching |
| US2 | US1 | Needs a linked child with a card and settings. e2e tests seed balances directly; manual testing in the app needs US6's top-up |
| US6 | US1 | Pause and resume are checked with US2's simulator, or with curl |
| US3 | US1 | Independent of US2, US4 and US5 |
| US4 | US1 | Figures are meaningful once US2 or US6 moves money. The backend auth-session tasks must finish before the watch handoff |
| US5 | US1 | The phone flow is independent. The watch flow (`RequestMoreFlow`) needs US4's watch tasks. Adds expiry to US3's scheduler processor; if US3 is not done, create the processor here |
| US7 | US1, US2 | Needs purchases to monitor |
| US8 | US1, US6 | The `card-sync` terminate job uses the queue and processor from US6 (T141). The watch-session revoke step needs US4's `AuthSession` tasks, and the refund-after-unlink check needs US2 |

### Within each story

- Write the tests first and confirm they fail.
- Backend: DTOs, then services, then controllers and module registration, then templates and events.
- Flutter: remote data source, then repository, then realtime handling, then Cubit, then widgets and pages, then routes and translations.
- Watch: models and stores, then networking and auth, then views and the complication, then tests.
- Commit the backend (`../chat-app-backend`) and this repo separately, on the same branch name.

### Parallel opportunities

- **Setup**: the compose prod file, guards, Riyadh util and spec, the ops alert service, e2e helpers, and all four Flutter setup tasks run in parallel. The constitution amendment is separate paperwork and can run alongside them.
- **Foundational**: the three wallet schemas, the seven family-core schemas, the constants and errors files, the allowance-math function and its spec, the issuer interface, and the nine Flutter entities all run in parallel. The backend and Flutter tracks are fully independent of each other.
- **Across stories**: once Foundational is done, one developer can take US1's backend while another takes US1's Flutter work against the contracts. After US1, US2, US6 and US3 can proceed in parallel. The watchOS work in US4 can start (copy, Xcode targets, models, Keychain) as soon as the contracts are stable.
- Tasks marked `[P]` in the same story touch different files and have no unfinished dependencies.

---

## Parallel Example: Foundational

```text
# Backend schemas together:
Task: "Create the LedgerAccount schema in ../chat-app-backend/src/modules/wallet/schemas/ledger-account.schema.ts"
Task: "Create the LedgerEntry schema in ../chat-app-backend/src/modules/wallet/schemas/ledger-entry.schema.ts"
Task: "Create the FamilyLink schema in ../chat-app-backend/src/modules/family-core/schemas/family-link.schema.ts"
Task: "Create the CardTransaction schema in ../chat-app-backend/src/modules/family-core/schemas/card-transaction.schema.ts"

# Flutter entities together:
Task: "Create the Money value object in lib/features/family_allowance/domain/entities/money.dart"
Task: "Create ChildSummary … in lib/features/family_allowance/domain/entities/child_summary.dart"
Task: "Create AllowanceRequest … in lib/features/family_allowance/domain/entities/allowance_request.dart"
```

## Parallel Example: User Story 1

```text
# Tests first, together:
Task: "Write ../chat-app-backend/src/modules/family/link-codes.service.spec.ts"
Task: "Write ../chat-app-backend/src/modules/family/family.service.spec.ts"
Task: "Write test/features/family_allowance/presentation/bloc/link_child_cubit_test.dart"
Task: "Write test/features/family_allowance/presentation/bloc/child_settings_cubit_test.dart"

# Then the Flutter Cubits together (different files):
Task: "Create FamilyRoleCubit in .../presentation/bloc/family_role_cubit.dart"
Task: "Create LinkChildCubit in .../presentation/bloc/link_child_cubit.dart"
Task: "Create LinkToParentCubit in .../presentation/bloc/link_to_parent_cubit.dart"
Task: "Create ChildSettingsCubit in .../presentation/bloc/child_settings_cubit.dart"
```

## Parallel Example: User Story 2

```text
Task: "Write table tests in ../chat-app-backend/src/modules/cards/authorization/decide-authorization.spec.ts"
Task: "Write ../chat-app-backend/src/modules/cards/card-authorization.service.spec.ts"
Task: "Write test/features/family_allowance/presentation/bloc/allowance_simulator_cubit_test.dart"
Task: "Implement the pure decideAuthorization() in ../chat-app-backend/src/modules/cards/authorization/decide-authorization.ts"
Task: "Create AllowanceDevRemoteDataSource in lib/features/family_allowance/data/datasources/allowance_dev_remote_data_source.dart"
```

## Parallel Example: User Story 4 (three tracks)

```text
# Backend track:
Task: "Create the AuthSession schema … in ../chat-app-backend/src/modules/auth/schemas/auth-session.schema.ts"
Task: "Write ../chat-app-backend/src/modules/notifications/apns-watch.client.spec.ts"
# Flutter track:
Task: "Create allowance_figures_card.dart and activity_tile.dart in lib/features/family_allowance/presentation/widgets/"
Task: "Write test/core/services/watch_session_service_test.dart"
# Watch track:
Task: "Rewrite ios/CiroWatch/Shared/AllowanceModels.swift per data-model §5"
Task: "Update ios/CiroWatch/Shared/SnapshotStore.swift: use key allowance.snapshot.v2 …"
Task: "Create ios/CiroWatch/App/Auth/KeychainTokenStore.swift"
```

## Parallel Example: User Story 5

```text
Task: "Write ../chat-app-backend/src/modules/allowance-requests/allowance-requests.service.spec.ts"
Task: "Create DTOs in ../chat-app-backend/src/modules/allowance-requests/dto/"
Task: "Create AllowanceRequestsRemoteDataSource in lib/features/family_allowance/data/datasources/allowance_requests_remote_data_source.dart"
Task: "Create lib/features/family_allowance/presentation/widgets/request_status_chip.dart"
```

---

## Implementation Strategy

### MVP first (US1 + US2 + US6)

1. Phase 1: Setup.
2. Phase 2: Foundational. This is critical, because it blocks every story.
3. Phase 3: US1. Validate linking and settings (quickstart §2 Link + Settings).
4. Phase 4: US2. Validate the purchase rules and concurrency through e2e and curl.
5. Phase 5: US6. The parent can now fund a child from the app, so US2 can be demonstrated end to end.
6. **Stop and validate**: run `test/allowance.e2e-spec.ts` and `test/card-events.e2e-spec.ts`, plus quickstart §3 steps 1–4.

### Incremental delivery

1. MVP (US1 + US2 + US6): a parent controls a child's spending.
2. Add US3: automatic monthly allowance.
3. Add US4: the child sees their money on the phone, and the watch app and complication ship.
4. Add US5: requests from the phone, the watch and actionable notifications.
5. Add US7 and US8: parent oversight and unlinking.
6. Polish: reconciliation, the Fuel migration, the load test, the production replica-set cut-over, and the release checks.

The plan's delivery phases (backend → Flutter → watch) still apply inside each story. Backend tasks come first in every story, so a backend-only release after Phases 3–10 still matches the plan's "Phase 1 exit criteria".

### Parallel team strategy

1. The whole team completes Setup and Foundational, with the backend and Flutter tracks running side by side.
2. Then:
   - **Backend developer**: the backend parts of US1 → US2 → US6 → US3 → US5 → US8, then reconciliation and the migration.
   - **Flutter developer**: the Flutter parts of US1 → US2 (simulator) → US6 → US3 → US4 (phone) → US5 → US7 → US8.
   - **iOS developer**: the US4 watch track (copy, Xcode targets, networking, push, complication), then the US5 watch flow and the native bridges (`WatchSessionBridge`, `NotificationActionBridge`).

---

## Notes

- `[P]` tasks touch different files and have no unfinished dependencies. The `[USx]` label maps each task to its story for traceability.
- Never use floating-point money anywhere. Backend amounts are `@IsInt()`, Flutter uses `Money(int halalas)`, and the watch uses `Int` halalas.
- Emit socket events and pushes only **after** a transaction commits, never inside it.
- The acting user always comes from the JWT. A `childId` in a path only addresses a resource and is re-checked through `FamilyAccessService`.
- **Sign-offs needed before release**:
  - **Product/security**: the separate watch device session (plan Risk #2).
  - **Fuel team**: confirm that legacy balances are in halalas, before the migration's `--apply`.
  - **Apple**: provision the APNs key for team `TY73VN2JFG`.
  - **Operations**: the production `OPS_ALERT_WEBHOOK_URL` target (plan Risk #12).
- The watch Xcode target task is manual, because it uses the Xcode UI rather than hand-editing `project.pbxproj` (research R19).
- Stop at any checkpoint to validate that story on its own.

### Implementation notes (where the build differs from the text above)

- **BullMQ job ids use `-`, not `:`.** BullMQ rejects `:` in custom job ids, so `payout:{childId}:{YYYY-MM}` as a job id is `payout-{childId}-{YYYY-MM}`, and `request-expire:{id}` is `request-expire-{id}`. The **ledger idempotency keys keep their `:` format** (`payout:{childId}:{YYYY-MM}` etc.): they are not job ids. The card-sync job keeps the name `card-sync:{cardId}:{op}`, with a dash-only job id.
- **Socket rev guard accepts an equal `rev`** and drops only a strictly lower one (contracts/socket-events.md says "≤ is dropped"). A REST refresh after Riyadh midnight changes today's figures without a rev bump, so `≤` would make it impossible to show the new day.
- **Flutter SQLite schema v1 has a few columns beyond data-model §4**: `children.item_json`; `parent_wallet` is keyed by `account_id` with a `frozen` column (`/wallet/me` returns an account id); a few extra columns on `allowance_transactions` and `allowance_requests`.
- **Flutter money display** formats from integer parts, never `NumberFormat.currency` on `halalas / 100` (that would need a `double`).
- **Mongoose schemas here do not auto-cast a string in a filter** for `Types.ObjectId` paths. Always pass an `ObjectId` (found the hard way in `AuthService.createDeviceSession`, which only the e2e caught).
- **Reconciliation re-checks a suspect account once after 750 ms** before alerting, so an in-flight transfer cannot raise a false `LEDGER_MISMATCH`.
- **The watch session is revoked after commit, not inside the unlink transaction**, and the child's watch hears about the unlink first (forced, not debounced) before its push tokens are deleted. A revoked `sid` also kills the watch's access token at once (`JwtStrategy` checks it), instead of waiting out the 15-minute expiry.
- **Watch push without an extra module**: the APNs ES256 provider token is signed with Node's `crypto`, so no second `JwtModule` is registered.
- **Watch app target must set `SUPPORTED_PLATFORMS = watchos watchsimulator` itself.** Flutter's project-level Release and Profile configurations set `SUPPORTED_PLATFORMS = iphoneos`, and Xcode's generated watch target inherits it. Debug builds and `-target` builds still pass, but `flutter build ios` (Release) compiles the watch app for iOS and fails with "Unable to resolve module dependency: 'WatchKit'". Set on all three configurations of the watch app, the complication and the test target.
- **"Embed Watch Content" must sit before "Thin Binary" and the `[CP]` Pods scripts** in Runner's build phases. Left at the end, Xcode reports "Cycle inside Runner" on a Release build. It now follows "Embed Frameworks".
- **Known performance flag**: SC-004 p95 is 339 ms at 20-way cross-child concurrency (target 300 ms). See `checklists/validation.md`.

