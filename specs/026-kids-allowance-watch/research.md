# Research: Kids Allowance with Apple Watch Companion (026)

**Date**: 2026-11-18 | **Plan**: [plan.md](plan.md) | **Spec**: [spec.md](spec.md)

This file records what was found in the three codebases and the decisions taken
before design. Each entry has a Decision, a Rationale, and the Alternatives that
were rejected. Paths are relative to each repo root unless stated.

---

## R0. What the codebases actually contain (findings that change the brief)

| # | Finding | Evidence | Consequence |
|---|---|---|---|
| F1 | The backend repo is checked out at `../chat-app-backend` (its git remote is `ZooZM/ciro-app-backend-local`). There is no `../ciro-app-backend-local` folder. | `git remote -v` | All backend paths in this plan are under `../chat-app-backend`. The branch `026-kids-allowance-watch` was created there from `main` (`bb0bf2e`). |
| F2 | The watch starter is at `../CiroWatch`, not `docs/ciro-watch-starter/`. | `ls ../CiroWatch` | Phase 3 copies it into `ios/CiroWatch/` in this repo so it is versioned with the Runner project. |
| F3 | **Production MongoDB is also a standalone `mongo:8` container**, not only local. | `docker-compose.yml` (used by `deploy.yml`) and `docker-compose.local.yml` both run `mongo:8` with root auth and no `--replSet`. | The transactions decision (R2) needs a one-time production change, not only a local one. |
| F4 | The backend keeps **one refresh token per user** and rotates it on every refresh. | `auth.service.ts` `refreshTokens()` → `generateAuthResponse()` → `usersService.updateRefreshToken()`; the check is `user.refreshToken !== refreshToken` → 401 `Refresh token revoked`. | If the watch refreshed with the phone's refresh token, whichever device refreshed second would be logged out (constitution IV-C treats that 401 as terminal). R8 adds per-device sessions. |
| F5 | Refresh and access tokens are signed with the same secret and payload and have no type claim, so a 365-day refresh token is accepted as a bearer access token by `JwtStrategy`. | `generateAuthResponse()`, `jwt.strategy.ts` | Pre-existing weakness. The watch stores a long-lived token, so R8 adds a `typ` claim and rejects refresh tokens as access tokens. |
| F6 | The "Ciro Fuel wallet" is `src/modules/ciro-fuel/wallets` **inside the Ciro app backend**: a `Wallet` schema (`ownerId` unique, integer `balance` ≥ 0, `currency: SAR`) whose controller, service and repository are all `// TODO`. Nothing imports `WalletsService`. The standalone Ciro Fuel backend (`../../ciro-fuel/ciro_fuel`) has no money wallet (it has `litre-balances`, which are fuel quantities). | grep, file reads | FR-024/FR-025 reduce to: move any existing `wallets` documents into the ledger as opening balances, verify, then delete the module (R16). |
| F7 | Backend unit tests on `main`: 3 suites / 10 tests already fail: `ciro-fuel/cars/cars.controller.spec.ts`, `ciro-fuel/wallets/wallets.controller.spec.ts`, `ciro-fuel/wallets/wallets.service.spec.ts`. The wallet specs test methods that were never written. | `npx jest` (297 passed, 10 failed) | The wallet specs are deleted with the Fuel wallet module. The cars failure is out of scope and must not be counted against this feature. |
| F8 | On iOS the Flutter app registers its **FCM** token with `platform: 'apns'`. `PushService` sends every token through `firebase-admin` (FCM). | `push_notification_service.dart:139`, `push.service.ts` | The existing `apns` value means "FCM token from an iPhone". A raw APNs token for the watch needs a new value: `apns-watch` (R9). |
| F9 | `DELETE /auth/device-token` removes **all** of the user's tokens. | `device-tokens.repository.ts` `deleteAllTokensForUser` | Phone logout also removes the watch's push token. That matches the watch logout requirement. |
| F10 | There is no account-deletion endpoint in the backend. | `users.controller.ts` has only `sync-contacts` | The spec's "child deletes their account → unlink" and "parent must unlink first" rules get a service hook (`FamilyService.handleAccountDeletion`) that the future delete-account flow must call. Nothing to wire today. |
| F11 | `ThrottlerModule` is configured but no `ThrottlerGuard` is applied anywhere. | grep | New endpoints that are abuse-prone (link-code claim, request creation) apply `@UseGuards(ThrottlerGuard)` with explicit limits. |
| F12 | The watch starter type-checks cleanly. | `swiftc -typecheck` against the watchOS 26.5 simulator SDK, target `arm64-apple-watchos10.0-simulator`, in Swift 5, Swift 6 strict, and `-default-isolation MainActor` (Xcode 26 template default): exit 0 for both the app and the complication sources. Both `.strings` files pass `plutil -lint`; every key used in Swift exists in both languages. | "Verify and fix" in Phase 3 is about behaviour against the spec (R11), plus building inside real Xcode targets (asset catalogs, Info.plist, entitlements, embedding), not about compile errors. |
| F13 | The Flutter app has one SQLite file `ciro_chat.db_v1` at schema version 19, owned by `ChatLocalDataSource`. `StatusLocalDataSource` opens the same file without a version. | `chat_local_data_source.dart:303-330` | R10 uses a separate database file. |
| F14 | Runner uses the UIScene lifecycle (`SceneDelegate: FlutterSceneDelegate`) and has no custom method channels yet. | `ios/Runner/AppDelegate.swift`, `SceneDelegate.swift` | Native bridges are registered as in-app plugins via `self.registrar(forPlugin:)` in `AppDelegate` (R8). |
| F15 | `local_auth` is not a dependency and `NSFaceIDUsageDescription` is missing from `Info.plist`. | `pubspec.yaml`, `Info.plist` | FR-014 needs both (R13). |

---

## R1. Backend module layout and security pattern

**Decision**: The five requested modules under `src/modules/` (`wallet` (ledger), `family`, `allowance`, `allowance-requests`, `cards`), plus one internal module, `family-core`. `family-core` has no controllers. It holds the shared schemas and repositories, ownership checks, the spend counter, the summary read model and the event fan-out. Without it, `cards`, `allowance`, `allowance-requests` and `family` would import each other in a cycle (plan Complexity Tracking #6). Each user-facing module is controller → service → repository extending `BaseRepository<T>`, with class-validator DTOs and the global `{ success, message, data }` envelope. Every controller has `@UseGuards(JwtAuthGuard)` at class level and reads the acting user only from `req.user.userId`. Parent-child ownership is checked in services through one helper, `FamilyAccessService.assertParentOf(actorId, childId)` / `assertIsLinkedChild(actorId)`. It throws `NotFoundException` (not 403) so callers cannot probe which children exist.

Machine-readable errors use the existing filter: services throw `new ConflictException({ message, error: 'INSUFFICIENT_FUNDS' })`. `GlobalExceptionFilter` copies `error` into `errorType`, so clients switch on `error`.

**Exceptions to "every endpoint uses JwtAuthGuard"** (all three are listed in the contracts):
1. `POST /dev/cards/simulate/*` and `POST /dev/wallet/simulate/top-up`: JwtAuthGuard **and** `AdminKeyGuard` (moved from `reels/` to `common/guards/`) **and** `NonProductionGuard`. The module is not even registered when `NODE_ENV=production`. The acting user still comes from the JWT.
2. `GET /admin/ledger/reconciliation`: `AdminKeyGuard` only. This is an operations endpoint with no user session, same as the existing reels admin precedent.
3. Issuer webhooks: **no route in this feature**. The `IssuerProvider.parseWebhook()` contract exists so the NymCard feature can add a signature-verified route without touching domain code.

**Rationale**: This matches the existing reels/auth modules. It explicitly avoids the `cars` / `car-ownerships` / `driver-invitations` pattern (no guards, owner id in body or URL).

**Alternatives rejected**: Putting a `childId` in the URL is fine for addressing. It is never trusted for authority; the service always re-checks the link. A global guard via `APP_GUARD` would also guard the existing unguarded routes and change their behaviour, so it was rejected as out of scope.

---

## R2. Ledger atomicity: single-node replica set vs a design that needs no transactions

**Decision**: **Run MongoDB as a single-node replica set everywhere** (local docker, production docker, and `MongoMemoryReplSet` in tests). Every money movement is one multi-document transaction (`session.withTransaction`) that does all of these together:
- inserts the immutable ledger entry (unique `idempotencyKey`)
- applies guarded `$inc`s to both cached account balances (`{ balanceHalalas: { $gte: amount } }` on the debit side of non-system accounts)
- updates the domain document (request status, payout record, card transaction, link)
- bumps the child's `rev`

Infra changes:
- `docker-compose.local.yml` and `docker-compose.yml`: `mongod --replSet rs0 --keyFile /etc/mongo-keyfile --bind_ip_all`. The keyfile is generated by a tiny init container into a named volume, because a replica set with auth enabled needs a keyfile. A one-shot `mongo-init-replica` service runs `rs.initiate({ _id: 'rs0', members: [{ _id: 0, host: '<service>:27017' }] })`, which is safe to run again.
- `MONGODB_URI` gains `replicaSet=rs0` (host-side tools use `directConnection=true`).
- **Production cut-over is a scheduled maintenance step** (stop app → restart mongo with the flags → `rs.initiate` → start app). Existing data on `ciro_mongodb_data` is kept, because converting a standalone to a one-member replica set does not rewrite data. Steps are in quickstart.md §6.
- Boot guard: `LedgerHealthService.onModuleInit` runs `hello`. If `setName` is missing, it logs `[LEDGER DISABLED] MongoDB is not a replica set` and sets `ledgerAvailable = false`. Every money endpoint then returns 503 `LEDGER_UNAVAILABLE`, card authorizations decline with `SERVICE_UNAVAILABLE`, and payout jobs fail so they retry. Chat and the rest of the app keep working.
- Tests: unit tests mock repositories. e2e uses `MongoMemoryReplSet.create({ replSet: { count: 1, storageEngine: 'wiredTiger' } })`. `mongodb-memory-server` 11.2.0 is already a devDependency.

**Rationale**:
- FR-023 (all-or-nothing) and FR-042 (one at a time per child) are exactly what transactions give. Write conflicts on the same account document abort one transaction, and `withTransaction` retries it, which serializes concurrent movements on a child without a custom lock.
- Cached balances stay exactly equal to the sum of entries, because both are written in one commit. That makes the FR-022 reconciliation a pure check, not a repair.
- The added cost is one infra change, with no extra application code paths to get wrong.

**Alternatives rejected**:
- *Journal-first + idempotent apply + recovery sweeper (no transactions)*: insert the entry as `pending`, apply `$inc`s guarded by an `appliedEntryIds` marker, mark it `applied`, and let a sweeper finish half-done entries. A crash between steps leaves money taken from one side and not yet added to the other until the sweeper runs, which breaks FR-023 for that window. It also needs compensation logic for every domain step (request status, payout status) and roughly three times as many failure-path tests.
- *One "family wallet" document holding the parent and all child balances*: transfers inside a family become single-document atomic, but the ledger entry is still a second document, so the entry and the balance are not atomic. Card purchases from different children would also contend on one document.
- *Per-account sequence numbers with unique `(account, seq)` multikey index*: atomic without transactions, but unusual enough that reviewers would struggle to check it, and reading the "tip" balance gets complicated.

---

## R3. Daily spend counter, concurrency, and the purchase path

**Decision**: Keep spent-today in Redis at `allowance:spent:{childUserId}:{riyadhDate}` (TTL 48 h), and check-and-increment it with one Lua script:

```lua
-- KEYS[1] spent key; ARGV[1] amount; ARGV[2] effectiveDailyLimit
local cur = redis.call('GET', KEYS[1])
if not cur then return -1 end                      -- MISS: caller rebuilds then retries once
if tonumber(cur) + tonumber(ARGV[1]) > tonumber(ARGV[2]) then return -2 end  -- over daily limit
return redis.call('INCRBY', KEYS[1], ARGV[1])
```

Purchase authorization (`CardAuthorizationService.authorize`), with a 1,500 ms total budget. On timeout or any infra error it declines with `SERVICE_UNAVAILABLE`, which is fail-closed:
1. Load the card, link, settings, today's boost, and the cached child balance (one read each).
2. Run the **pure** `decideAuthorization()` (R7) on that snapshot. A decline here is recorded and returned.
3. Reserve the amount in Redis with the Lua script, passing `effectiveDailyLimit = dailyLimit + boost(today)`.
   - `-2` → decline `OVER_DAILY_LIMIT`.
   - `-1` → rebuild the counter from ledger entries for that Riyadh day with `SET key value NX EX 172800`, then run the script once more.
4. In one Mongo transaction: insert the `card_transactions` record and the `purchase` ledger entry, and `$inc` the child account with the `$gte` guard. If the guard fails → abort, release the Redis reservation (`DECRBY`, made idempotent by `SET allowance:comp:{cardTxnId} 1 NX`), and decline `INSUFFICIENT_BALANCE`.
5. After commit: emit socket events and push notifications (never inside the transaction).

Refunds credit the balance in a transaction. If the original purchase's `riyadhDate` is today, they also `DECRBY` the counter (floored at 0 by script). Refunds never exceed `amount − refundedHalalas` on the original, enforced with a guarded `$inc` on the purchase record in the same transaction.

**Rationale**:
- The Lua script makes "spent today never exceeds the effective limit" atomic across concurrent purchases (US2-7, SC-004).
- The Mongo guard makes "balance never below 0" atomic.
- The FR-040 order is kept: limit check (4) runs before balance check (5).
- If the process crashes between steps 3 and 4, Redis over-counts, which is the safe direction: the child sees less available, never more. The key expires after 48 h and the nightly reconciliation (R15) rewrites drift for the current day.
- The user's brief requires Redis for this counter.

**Alternatives rejected**: Computing spent-today from Mongo inside the transaction is serializable only through write conflicts on the account document. It would work, but it ignores the brief's Redis requirement and costs an aggregation on every purchase. A per-child Redis lock (Redlock) is extra moving parts that the Lua script plus the Mongo guard already make unnecessary.

**Concurrency edge cases from the spec**:
- *Pull-back during a purchase*: both write the child account inside transactions, so Mongo serializes them.
- *Approval during a purchase*: the purchase reads the boost in step 1. If the approval commits after that, the purchase is evaluated "entirely before" the approval, which the spec allows.

---

## R4. Money representation

**Decision**: Integer **halalas** end to end.
- **Backend**: fields are named `…Halalas`; DTOs use `@IsInt() @Min(1) @Max(MAX_AMOUNT_HALALAS)`; the schema validator is `Number.isSafeInteger`. Every API amount is `{ "…Halalas": 2500 }` with a top-level `"currency": "SAR"` on each money-bearing object.
- **Flutter**: domain `Money` value object wrapping `int halalas`. Input parsing goes string → halalas with no `double`: `^\d{1,7}(\.\d{1,2})?$`, so more than 2 decimals is rejected (FR-020). Display uses `NumberFormat.currency(decimalDigits: 2)` with the locale.
- **Watch**: `Int` halalas in models, displayed as `Decimal(halalas) / 100` with `.precision(.fractionLength(2))`. The starter's `0...2` fraction length breaks US4-1 ("2 decimals") and is fixed. The compact complication slots keep compact notation because space is too small.

Product caps come from env: `ALLOWANCE_MAX_AMOUNT_HALALAS` (default 1,000,000 = 10,000.00 SAR), `ALLOWANCE_MAX_REQUEST_HALALAS` (default 50,000 = 500.00 SAR, which replaces the starter's hard-coded 500). The spec leaves these as product configuration.

**Alternatives rejected**: `Decimal128` in Mongo (no arithmetic in `$inc` guards across types, awkward in JS). Floats were forbidden by the brief.

---

## R5. Asia/Riyadh time

**Decision**: A single `riyadh-time.util.ts` with these functions, all unit-tested:
- `riyadhDate(d): 'YYYY-MM-DD'`
- `riyadhMonth(d): 'YYYY-MM'`
- `riyadhDayStartUtc(date)`
- `nextRiyadhMidnightUtc(d)`
- `effectivePayoutDate(month, payoutDay)` (clamps 29–31 to the month's last day)
- `currentAllowanceWindow(settings, payouts, now)`

It uses `Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Riyadh' })` for formatting and UTC+3 arithmetic for boundaries (Saudi Arabia has no DST). BullMQ job schedulers take `tz: 'Asia/Riyadh'`. Every stored record carries `riyadhDate` so day-scoped queries never recompute it.

**Alternatives rejected**: Adding luxon/date-fns-tz. `Intl` and fixed-offset arithmetic cover every case in the spec, so the extra dependency is not needed.

---

## R6. IssuerProvider interface (shaped for NymCard)

**Decision**: Mirror the reels moderation pattern (`MODERATION_PROVIDER` symbol + `useFactory` on an env var). Add `ISSUER_PROVIDER` with Joi `.valid('stub').default('stub')`; `nymcard` gets added to `.valid()` with its adapter later. The interface (full text in [contracts/issuer-provider.md](contracts/issuer-provider.md)) separates:
- **Outbound card management**: `issueCard`, `freezeCard`, `unfreezeCard`, `terminateCard`. Our DB is the source of truth for `card.status` in decisions. Issuer freeze is defence in depth, pushed after commit with a BullMQ retry job.
- **Inbound events**: `parseWebhook(headers, rawBody) → IssuerEvent` verifies the signature and normalizes into `authorization_request | clearing | reversal | refund | card_status`.
- **Synchronous authorization reply**: `formatAuthorizationResponse(decision, event)`, because NymCard-style issuers expect a provider-specific body within about 2 s.

Domain handling is provider-agnostic: `CardEventsService.handle(event)` → `CardAuthorizationService.authorize()` / `settle()` / `reverse()` / `refund()`. Every inbound event is idempotent on `(provider, issuerTxnId)` (unique index).

How each event type maps to the ledger:

| Event | Ledger effect |
|---|---|
| Authorization approved | `purchase` entry posted at authorization time (spec: "approved purchase takes the amount off the balance") |
| Clearing, same amount | No ledger change; mark the transaction `settled` |
| Clearing, different amount | `clearing_adjustment` entry for the difference |
| Reversal | Credit back; same-day counter release |
| Refund | Credit; same-day counter release |

**Stub**:
- `issueCard` returns `stub_<uuid>`, `last4` from random digits.
- freeze, unfreeze and terminate are no-ops.
- `parseWebhook` is unused.

The dev simulation endpoint builds `IssuerEvent`s and calls the **same** `CardEventsService.handle()`, so simulated purchases go through exactly the same rules and recording as real ones (FR-060).

Category for real purchases comes from MCC through a pure `categoryFromMcc()` table, delivered with the NymCard adapter. The stub takes the category explicitly, including the always-blocked ones so they can be tested.

---

## R7. Authorization decision as a pure function

**Decision**: `src/modules/cards/authorization/decide-authorization.ts`, with no I/O:

```ts
decideAuthorization({
  cardStatus,                 // 'active' | 'paused' | 'inactive'
  category, blockedCategories, // includes ALWAYS_BLOCKED (gambling, alcohol_tobacco, adult)
  amountHalalas, perPurchaseMaxHalalas,
  effectiveDailyLimitHalalas, spentTodayHalalas,
  balanceHalalas,
}): { approved: true } | { approved: false; reason: DeclineReason }
```

Order (FR-040):
1. `inactive` → `CARD_INACTIVE` (unlinked card; not in FR-040's list because the spec only says unlinked cards "stop working")
2. `paused` → `CARD_PAUSED`
3. blocked → `BLOCKED_CATEGORY`
4. `amount > perPurchaseMax` → `OVER_PER_PURCHASE_LIMIT`
5. `amount > effectiveLimit − spentToday` → `OVER_DAILY_LIMIT`
6. `amount > balance` → `INSUFFICIENT_BALANCE`

`SERVICE_UNAVAILABLE` is produced only by the service wrapper. `amount ≤ 0` or a non-integer throws (a programming error, not a decline).

Table tests in Jest cover every acceptance scenario in US2 (exact limit approved; +1 halala declined; first-reason-wins when several apply; limit lowered below spent → `OVER_DAILY_LIMIT`).

`availableToday()` is a separate pure function implementing the spec definition, `max(0, min(effective − spent, balance))`, used by summaries and tested next to it.

---

## R8. Watch authentication: separate device session, WatchConnectivity handoff, logout

**Decision**:
1. **Backend: per-device sessions.** New `auth_sessions` collection and `POST /auth/device-sessions` (JwtAuthGuard, body `{ deviceType: 'watch' }`). It mints a new access/refresh pair for the **same user** whose payload carries `sid` (session id). The refresh token is stored as a SHA-256 hash and rotated per session.
   - `POST /auth/refresh`: if the token has `sid`, validate against that session; otherwise the legacy single-token path runs unchanged.
   - Revocation uses the same two 401 messages, so both the phone's and the watch's refresh logic treat it identically.
   - One active watch session per user: minting a new one revokes the previous one.
   - `DELETE /auth/device-sessions/watch` revokes it.
   - Revoking a watch session (replace, logout, unlink) also deletes that user's `apns-watch` device tokens, so a signed-out watch gets no more background pushes. On unlink, the final watch refresh push is sent first.
   - The linked-child check for `POST /auth/device-sessions` reads `family_links` through `MongooseModule.forFeature` inside `AuthModule`. `AuthModule` must not import `FamilyCoreModule`: `FamilyCoreModule` imports `ChatModule`, which already imports `AuthModule`, so that import would create a module cycle.
   - Hardening (F5): all newly minted refresh tokens carry `typ: 'refresh'`, and `JwtStrategy.validate` rejects `typ === 'refresh'`. Tokens minted before this change are unaffected until they rotate.
2. **Phone → watch handoff.**
   - Flutter `WatchSessionService` (`lib/core/services/`) calls MethodChannel `ciro/watch_session`.
   - Native `WatchSessionBridge` in Runner is a `FlutterPlugin` registered with `self.registrar(forPlugin: "WatchSessionBridge")` in `AppDelegate`. It owns the `WCSession` and uses **`updateApplicationContext`**, so the latest state always wins: tokens, or a `clear` marker that also overwrites the stored tokens.
   - The phone sends tokens when **all** of these hold: the user is a linked child, `isPaired && isWatchAppInstalled`, and it has no watch session yet or the watch asks via `sendMessage({ "type": "requestTokens" })`.
   - Payload: `{ v: 1, kind: 'tokens', accessToken, refreshToken, userId, apiBaseUrl, issuedAt }`.
   - The watch moves the tokens into its Keychain immediately (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`; background refresh needs after-first-unlock). It calls `/auth/refresh` itself through a coalescing `TokenRefresher` actor that mirrors `TokenRefreshService`: only the two revocation messages clear the Keychain, and everything else retries with backoff.
3. **Logout teardown (constitution amendment, V-A).** A new step goes after `PushNotificationService.dispose()` and before local data is cleared, because it needs the still-valid access token: `WatchSessionService.revokeAndClear()` = `DELETE /auth/device-sessions/watch` (best effort, 3 s timeout) + `updateApplicationContext({ v: 1, kind: 'clear' })`. A second new step after `ChatLocalDataSource.clearAllData()` is `AllowanceLocalDataSource.clearAll()`. The constitution goes 1.3.0 → 1.4.0 (MINOR, additive), updated in the same PR as `speckit-constitution.md` §1 and §6. The same amendment limits principle III's offline-queue and optimistic-write rules to chat messages, because money writes are online-only. It is merged in the Setup phase, before any logout change, and `clearAll()` keeps its streams open and emits empty values, so no Cubit reset step is needed.

**Rationale**: F4 makes "hand the phone's tokens to the watch" unworkable: the first refresh by either device would log the other out, and constitution IV-C forbids treating that silently. A separate session for the same child keeps "the iPhone hands the child's tokens to the watch" and "the watch calls `POST /auth/refresh` itself" true. Server-side revocation keeps logout effective even when the watch is off and never receives the `clear` context.

**Alternatives rejected**:
- Sharing one token family, with the phone and the watch forwarding each new pair to the other over WatchConnectivity: races whenever both refresh, and breaks whenever the devices are apart (exactly the FR-073 case).
- Watch proxies everything through the phone: breaks FR-073 (request from the watch without the phone).
- Changing the legacy refresh path to multi-token for all clients: a bigger auth change than this feature needs.

---

## R9. Watch freshness without polling

**Decision**:
- **On activation**: `scenePhase == .active` → `store.refresh()` (already in the starter).
- **Push straight to the watch**:
  - The watch app calls `WKApplication.shared().registerForRemoteNotifications()` and posts the hex token to `POST /auth/device-token` with `{ platform: 'apns-watch', locale }`.
  - The backend adds `ApnsWatchClient`, which uses Node's built-in `http2` and an ES256 provider JWT signed with `@nestjs/jwt`'s `JwtService`, so there is no new npm dependency.
  - Env: `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `APNS_WATCH_TOPIC=com.cirochat.zooz.chinaparts.watchkitapp`, `APNS_ENV=sandbox|production`. If unset, watch pushes are disabled with one warning, the same as `FIREBASE_SERVICE_ACCOUNT`.
  - Watch pushes are **background pushes** (`apns-push-type: background`, priority 5, `content-available: 1`, `{ type, childId, rev }`).
  - On receipt, the watch refreshes and calls `WidgetCenter.shared.reloadTimelines(ofKind:)` only if content changed. While the app is in the foreground, background pushes usually reach it within seconds, which covers FR-090 / SC-001. Apple does not guarantee the timing of priority-5 pushes, so validation measures SC-001 with the phone app in the background as well (plan Risk #11).
- **Visible notifications (FR-075, as clarified 2026-11-18)** go to the phone through FCM. watchOS mirrors them to the watch when the iPhone is locked and the watch is worn.
  - Not sending visible alerts straight to the watch avoids duplicate banners: a mirrored alert plus a direct one, which watchOS does not merge.
  - Known limit: if the phone is off or out of range, the watch still updates its figures and complication through background pushes, but shows no banner.
  - Follow-up option, not in scope: direct watch alerts with a server-side presence heuristic.
- **Midnight complication reset (FR-091)**: the summary carries `nextDay: { startsAt, availableTodayHalalas }`, computed server-side as `min(dailyLimit, balance)`, because the boost and spent-today both reset. The complication timeline gets a second entry at `startsAt`, so the reset needs no network access.
- **Dev fallback**: when the watch has no push registration in a `DEBUG` build, it refreshes every 15 s while on screen. The loop is wrapped in `#if DEBUG` and compiled out of Release, which keeps the "no polling in production" rule.

**Rationale**: watchOS apps cannot hold a Socket.IO connection. Apple TN3135 limits low-level networking and `URLSessionWebSocketTask` on watchOS to audio-streaming and call contexts. APNs is the only no-polling channel that works when the phone is not present (FR-073 context).

**Alternatives rejected**: Firebase Messaging SDK on watchOS (watchOS support is community-level, and it would mix an SPM Firebase into a CocoaPods Firebase project). Relaying socket events from the phone through `WCSession.sendMessage` alone only works while the phone app is in the foreground, because the constitution disconnects the socket on `paused`. It is kept as a free extra hint when the phone app is open.

---

## R10. Flutter local cache

**Decision**: A separate SQLite file, `ciro_allowance.db` (schema v1), owned by `AllowanceLocalDataSource` (`@LazySingleton`). Network → SQLite → stream → Cubit, as required by speckit-constitution §8: no Cubit emits straight from a network response. Each cached row has `synced_at`, which drives the "last updated" label for FR-074. Socket events with a `rev` lower than the cached `rev` are dropped, so idempotent, out-of-order events are harmless (constitution IV idempotency).

**Rationale**: Leaves the chat DB (v19, long `onUpgrade` chain) untouched, scopes the logout `clearAll()` cleanly, and lets this feature evolve its schema on its own.

**Alternatives rejected**: Adding tables to `ciro_chat.db_v1` v20 couples migrations across features for no benefit. SharedPreferences is not approved for this data (constitution III).

---

## R11. Watch starter: behaviour fixes (it already compiles, F12)

| Starter behaviour | Spec | Fix |
|---|---|---|
| `AllowanceSummary` computes `remainingToday` / `remainingThisMonth` on the watch from `dailyLimit`, `spentToday`, `monthlyAllowance` | Definitions in spec (effective limit includes boosts; allowance-month window; payouts) | Watch displays server-computed `availableTodayHalalas`, `leftThisMonthHalalas`, `balanceHalalas`, with progress denominators from the server (`effectiveDailyLimitHalalas`, `allowancePaidThisMonthHalalas`). |
| `adjusted(for:)` zeroes `spentToday` across days but keeps a boosted limit | US5-6 (boost resets) | Replace with the server `nextDay` projection (R9). |
| `Decimal` money, `fractionLength(0...2)` | FR-020, US4-1 "2 decimals" | Int halalas; `fractionLength(2)`. |
| Request statuses lack `expired`, `cancelled`; no `note` | FR-052, FR-054, FR-057 | Add statuses, `approvedAmountHalalas`, `parentNote`; update both `switch`es. |
| Transaction kinds `purchase, refund, topUp, declined`; no decline reason | FR-070 (declined with reason), FR-080 kinds | Kinds from contract; show localized decline reason. |
| `canRequestMore` is false while the card is frozen | Spec does not forbid requests while paused ("pausing does not cancel a pending request") | Allow; the server decides. |
| Crown-only amount, range `5...500` hard-coded | Assumption: presets 5/10/20/50 + crown; max from backend | Preset chips + crown fine adjust; max from `summary.limits.maxRequestHalalas`. |
| No "last updated" shown offline | FR-074 | Show `updatedAt` relative time when the last refresh failed. |
| 15 s polling loop | "No polling in production" | `#if DEBUG` only, and only when push is not registered (R9). |
| `MockAllowanceService` | Real backend | `APIAllowanceService` (URLSession async/await, `TokenRefresher` actor); the mock stays for `#Preview` and UI tests. |
| No "not linked / not signed in" state | Watch is child-only | "Open Ciro on your iPhone" empty state when the Keychain has no tokens or the role is not child. |

---

## R12. Socket events and push payloads

**Decision**:
- **Socket**: Add `ChatGateway.emitToUser(userId, event, payload)` → `this.server.to(\`user:${userId}\`).emit(...)`. The `user:` room already exists and the Redis adapter fans it out across instances. Events: `allowanceUpdated`, `allowanceRequestCreated`, `allowanceRequestResolved`, plus `familyLinkClaimed`, which tells the parent's QR screen that the child scanned and confirmed. Payloads carry `childId` and `rev`, and `allowanceUpdated` carries the fresh summary so clients can write it straight to SQLite.
- **Flutter SocketService**: listener lists (`addAllowanceListener` style, same as `addUserStatusListener`), because several Cubits listen at once. Every handler follows IV-A (`if (data == null || data is! Map) return; final map = Map<String, dynamic>.from(data);`).
- **Push**: `AllowanceNotifier` composes a localized message and calls a generalized `PushService.sendToUser(userId, message, { audience: 'phone' | 'watch' | 'all' })`. It routes `fcm`/`apns` tokens through FCM and `apns-watch` tokens through `ApnsWatchClient`. Locale comes from a new optional `locale` (`ar` | `en`, default `ar`) on `POST /auth/device-token`; the Flutter app sends `context.locale.languageCode`. Templates live in `allowance-notification.templates.ts` (ar/en). All types and payloads are in [contracts/push-notifications.md](contracts/push-notifications.md).
- **Parent request actions (FR-053)**: FCM `apns.payload.aps.category = 'ALLOWANCE_REQUEST'`. Runner registers that category with actions `APPROVE_FULL` and `DECLINE`, both with `[.authenticationRequired, .foreground]`, so iOS requires the device unlock method (this satisfies FR-014) and then opens the app.
  - Native `NotificationActionBridge` captures `response.actionIdentifier` in `AppDelegate.userNotificationCenter(_:didReceive:)` (which then calls `super`), buffers it until Flutter asks, and forwards it on MethodChannel `ciro/notification_actions`.
  - Fallback: tapping the body opens the request sheet with Approve / Decline, which is still 2 taps (SC-003). This is also the Android path, because Android notifications have no action buttons (spec FR-053).

---

## R13. Biometric confirmation (FR-014)

**Decision**: Add `local_auth` (new pubspec dependency) and `NSFaceIDUsageDescription`. `BiometricGateService` in `lib/core/services/` wraps `authenticate(localizedReason, options: AuthenticationOptions(biometricOnly: false, stickyAuth: true))`, so passcode fallback is allowed. Cubits for money moves and settings saves receive the gate through constructor injection and call it before the network call. A failed or cancelled gate emits a non-error "cancelled" state. Notification actions do not call the gate again, because iOS already required the unlock (R12).

---

## R14. Scheduled work (BullMQ, Asia/Riyadh)

**Decision**: One queue, `allowance-scheduler`, using `queue.upsertJobScheduler` (bullmq 5.73), plus per-item jobs:

| Scheduler id | Pattern (tz Asia/Riyadh) | Work |
|---|---|---|
| `allowance-payout-daily` | `0 6 * * *` | Fan out `payout` jobs, `jobId = payout:{childId}:{YYYY-MM}`, for every active link where `monthlyAmount > 0`, the month ≥ `payoutsActiveFromMonth`, `today ≥ effectivePayoutDate(month)`, and there is no `allowance_payouts` row for `(child, month)`. |
| `allowance-payout-reminder` | `0 18 * * *` | For parents whose children are due tomorrow and whose wallet is below the sum due → reminder (Redis `SET NX` per parent per date) (FR-033). |
| `allowance-request-expiry-sweep` | `*/10 * * * *` | Expire any `pending` request past `expiresAt` (backs up the per-request delayed job `request-expire:{id}`, delay 24 h). |

Payout jobs:
- **System errors** (Mongo or ledger unavailable) throw, so BullMQ retries: `attempts: 6`, exponential backoff starting at 2 min, all within the same morning. The parent is not told "insufficient funds". When the last attempt fails, the processor's final-failure handler writes a `failed` row with `failureReason: 'SERVICE_UNAVAILABLE'`, notifies the parent with Pay now (the text never mentions funds), and raises the ops alert `PAYOUT_SYSTEM_FAILURE` (SC-006). If writing the row fails too, the ops alert still goes out.
- **Insufficient funds** is a business outcome: the `allowance_payouts` row is written with `status: 'failed'` and nothing is retried automatically (FR-032).
- "Pay now" reuses the ledger idempotency key `payout:{childId}:{YYYY-MM}`, so a double tap or a race with the scheduler cannot pay twice. The unique `(childUserId, month)` index enforces FR-034.

Payout-day rules (spec edge cases):
- `payoutsActiveFromMonth` is set each time the allowance goes from 0 to > 0, both on first set-up and when it is turned back on. It is the current month if today is before the payout date (or on it before 06:00), else next month. This gives "first payout on the next payout day, no proration".
- Changing the day to an earlier day already passed this month (and not yet paid) is caught up by the next 06:00 run in the same calendar month, so no month is skipped. Changing it to a later day after this month was paid does nothing until next month, so nothing is paid twice.

---

## R15. Reconciliation (FR-022)

**Decision**: The nightly job `ledger-reconciliation` (`0 3 * * *`, Asia/Riyadh) runs on the wallet module's own queue, `ledger-maintenance`, so the shared wallet's check does not depend on the allowance module:
- For each account, compare the cached `balanceHalalas` with `Σcredit − Σdebit` from `ledger_entries` (aggregation over the `{creditAccountId}` / `{debitAccountId}` indexes).
- Other modules register extra checks with `ReconciliationService.registerCheck(name, fn)`. `family-core` registers the spent-counter check: it recomputes today's Redis spent counter for every child from ledger entries, and a mismatch with no purchase in flight is rewritten and logged.
- Mismatches are written to `ledger_reconciliation_reports` and raise an ops alert through `OpsAlertService`: an `[OPS ALERT] LEDGER_MISMATCH` error log line, plus a POST to `OPS_ALERT_WEBHOOK_URL` when it is set (FR-022).
- Operations read the reports via `GET /admin/ledger/reconciliation` (AdminKeyGuard).

The jest "ledger invariants" suite asserts cached == derived after randomized sequences of movements against `MongoMemoryReplSet`.

---

## R16. Ciro Fuel wallet → shared wallet (FR-024, FR-025, SC-011)

**Decision**:
1. The new `wallet` module owns collections `ledger_accounts` and `ledger_entries`, which avoids colliding with the Fuel `wallets` collection. It exports `WalletService`: `getOrCreateUserWallet`, `getBalance`, `transfer(…)` (internal, transaction-aware), and `postSystemEntry`. These are the only money APIs any module may use.
2. Script `src/scripts/migrate-fuel-wallets.ts`, run with `npx ts-node -r tsconfig-paths/register`, has these modes:
   - `--dry-run`: counts the documents and their total.
   - `--apply`: for each `wallets` document with `balance > 0`, posts a `migration_opening` entry from system account `system:fuel_migration` to the owner's `user_wallet`, with `idempotencyKey: fuel-migration:{walletId}`, so re-running is safe.
   - `--verify`: for each legacy document, the shared balance must be ≥ the legacy balance, and the sum of `migration_opening` entries must equal the legacy total exactly. It writes a JSON report and exits non-zero on any difference.
   - `--retire-legacy`: only after a passing verify, it renames `wallets` → `legacy_fuel_wallets_<YYYYMMDD>`. Dropping that collection is a follow-up after a retention window.
3. Delete `src/modules/ciro-fuel/wallets/` (including its 2 failing specs) and remove `WalletsModule` from `app.module.ts`. Fuel modules that need money import `WalletModule`.
4. **Precondition to confirm with the Fuel team before `--apply`**: legacy `balance` is in halalas. This is assumed from Fuel's `money.util.ts` `toCents`. If any legacy balance is not an integer, the migration aborts.

**Rationale**: No Fuel money flows exist yet (F6), so "Fuel flows behave exactly as before" holds trivially once the empty module is removed. The only data risk is existing `wallets` documents, which the verify step covers (SC-011).

---

## R17. Linking codes

**Decision**:
- **Code**: 16 random bytes, base64url. QR payload is `cirochat://family/link?c=<code>`. The Redis key `family:link:{code}` holds `{ parentUserId, state: 'issued' | 'claimed', childUserId?, createdAt }` with `EX 600` (FR-001, 10 min).
- **Steps**:
  1. Parent `POST /family/link-codes` (refused if the parent is a linked child or already has 10 children).
  2. Child `POST /family/link-codes/preview` returns the parent's display name and has no side effects.
  3. Child `POST /family/link-codes/claim` is the child's confirmation. A Lua compare-and-set moves `issued → claimed` and keeps the TTL, so a code can be claimed once. The parent's screen gets the socket event `familyLinkClaimed`.
  4. Parent `GET /family/link-codes/{code}` returns the child's name and phone.
  5. Parent `POST /family/link-codes/{code}/confirm` creates the link in a transaction: partial unique index on active `childUserId`, re-checks of the role rules, ≤ 10 children, child `ledger_account`, default settings, and stub card issuance. Then it `DEL`s the code.
- Eligibility errors (each a distinct `error` code for the specific messages in the spec): `LINK_CODE_INVALID_OR_EXPIRED`, `LINK_CODE_ALREADY_USED`, `CANNOT_LINK_SELF`, `CHILD_ALREADY_LINKED`, `ACCOUNT_IS_PARENT`, `ACCOUNT_IS_CHILD`, `MAX_CHILDREN_REACHED`.
- Claim and preview are rate-limited with `ThrottlerGuard` (10/min per user) against code guessing; 128-bit codes already make guessing infeasible.
- A linked child's pre-existing `user_wallet` (if any) is frozen while linked: `WalletService` rejects every movement on it (FR-008). Peer-to-peer transfers are not in scope, so nothing else needs blocking.

---

## R18. Hidden test screen (FR-060–062)

**Decision**: `AllowanceSimulatorPage` exists only when compiled with `--dart-define=ENABLE_DEV_TOOLS=true`. `const bool kDevTools = bool.fromEnvironment('ENABLE_DEV_TOOLS')` guards both the `GoRoute` and the hidden entry (7 taps on the wallet header), so production builds tree-shake it. It is not gated on `kReleaseMode`, because testers use release-mode TestFlight staging builds. The admin key comes from `--dart-define=DEV_ADMIN_API_KEY=…` for staging only. The backend endpoint is removed in `NODE_ENV=production` in any case, so a leaked staging key cannot reach production.

"Simultaneous purchases" sends N independent HTTP requests through `Future.wait`, which fires them at the same moment (FR-062). The backend e2e and the SC-004 load script (`test/allowance-load.e2e-spec.ts`: 1,000 purchases including 100 concurrent pairs) do the same with `Promise.all`.

---

## R19. Xcode integration of the watch targets

**Decision**: Phase 3 creates the targets through the Xcode UI (the steps in the starter README), not by hand-editing `project.pbxproj` (objectVersion 54).
- **Targets**: "CiroWatch Watch App" (`com.cirochat.zooz.chinaparts.watchkitapp`, watchOS 10.0) and "CiroComplication" (`com.cirochat.zooz.chinaparts.watchkitapp.CiroComplication`, embedded in the watch app).
- **App Group**: `group.com.cirochat.zooz.chinaparts.watch` on both watch targets. Runner does not need it, because the phone talks to the watch only through WCSession.
- **Versioning**: the watch targets' xcconfigs `#include "../Flutter/Generated.xcconfig"` so `CFBundleShortVersionString` / `CFBundleVersion` follow `FLUTTER_BUILD_NAME` / `FLUTTER_BUILD_NUMBER`. App Store validation rejects a watch app whose version differs from its companion.
- **Watch app capabilities**: Push Notifications (`aps-environment`) plus Background Modes → Remote notifications, which background pushes need (R9). Keychain Sharing is not needed, because only the watch app reads its tokens and the complication reads the App Group snapshot.
- **CI check**: `xcodebuild -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" -destination 'generic/platform=watchOS Simulator' build`. `flutter build ios` must still succeed, because Runner embeds the watch app in its "Embed Watch Content" phase. The Podfile is unchanged; the watch uses no pods.

**Risk**: `flutter run` can fail to choose a destination when a watch target exists (known Flutter tooling issue). The workaround is in the starter README and quickstart: run the watch scheme from Xcode, and run Flutter as normal for the phone.
