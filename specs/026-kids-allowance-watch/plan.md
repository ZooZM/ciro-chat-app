# Implementation Plan: Kids Allowance with Apple Watch Companion

**Branch**: `026-kids-allowance-watch` (this repo **and** `../chat-app-backend`) | **Date**: 2026-11-18 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/026-kids-allowance-watch/spec.md`
**Design docs**: [research.md](research.md) · [data-model.md](data-model.md) · [contracts/](contracts/) · [quickstart.md](quickstart.md)

## Summary

Parents link a child's Ciro account with a one-time QR code, then set a monthly allowance, a daily limit, a per-purchase maximum and blocked categories. The child spends with a simulated card, asks for more money from the phone or the Apple Watch, and sees what they can spend today. A watch complication shows that figure too.

There are three deliverables, built in three phases that can each be tested on their own:

1. **Backend** (`../chat-app-backend`, NestJS 11). Six new modules: `wallet`, `family-core`, `family`, `allowance`, `allowance-requests`, `cards`.
   - The **append-only double-entry ledger** keeps amounts in integer halalas, with a unique idempotency key on every entry.
   - Every money movement is one MongoDB transaction. MongoDB therefore becomes a single-node replica set locally, in tests, **and in production**, which is also standalone today (research F3, R2).
   - Card purchases go through an `IssuerProvider` interface (default `stub`) and a pure, unit-tested authorization decision. Daily spend is an atomic Redis Lua counter keyed by child and Riyadh date.
   - Payouts, reminders, request expiry and reconciliation are BullMQ job schedulers in Asia/Riyadh.
   - Realtime goes through `ChatGateway` user rooms and the existing `PushService`.
   - The empty Ciro Fuel wallet module is migrated and deleted (FR-024/025).
2. **Flutter** (`lib/features/family_allowance/`). Clean Architecture, Cubits, an offline-first SQLite cache in its own file, and screens reached from the existing wallet section.
   - The wallet tab branches on role (FR-076), and the parent's balance card becomes real (FR-026).
   - Money moves need biometric or passcode confirmation through `local_auth` (FR-014).
   - Socket events go through `SocketService` with the IV-A pattern.
   - A hidden simulator screen exists only in dev/staging builds.
3. **watchOS** (native SwiftUI, `ios/CiroWatch/`, from the `../CiroWatch` starter, which already type-checks; research F12).
   - The watch calls the backend directly with **its own device session**. The iPhone hands it over through WatchConnectivity, the watch keeps the tokens in its Keychain, and it calls `POST /auth/refresh` itself. A separate session is needed because the backend keeps one rotating refresh token per user (research F4, R8).
   - It refreshes when it becomes active and when an APNs background push arrives. It never polls in production.
   - Clearing the watch session becomes a new step in the constitution's logout teardown. Constitution amendment 1.4.0 adds it, and also limits principle III's offline-queue rules to chat messages. The amendment is merged in the Setup phase, before any code that depends on it.

## Technical Context

| | Backend | Flutter app | watchOS app |
|---|---|---|---|
| **Language/Version** | TypeScript 5.7, Node 22 | Dart ^3.9.2, Flutter 3.41.9 | Swift 6 toolchain (Xcode 26.5), Swift 5 or 6 language mode both compile (F12) |
| **Primary Dependencies** | NestJS 11, Mongoose 9.4 (driver 7.1), ioredis 5, BullMQ 5.73 (`upsertJobScheduler`), firebase-admin 13, Joi, class-validator; Node `http2` for APNs (no new npm deps) | flutter_bloc 9, get_it/injectable, dio 5, sqflite 2.4, socket_io_client 3.1, firebase_messaging 15, flutter_local_notifications 18, easy_localization 3, go_router 17, mobile_scanner 7.3, qr_flutter 4.1, fpdart; **new: `local_auth`** | SwiftUI, WidgetKit, WatchConnectivity, Security (Keychain), UserNotifications, Observation; no third-party packages |
| **Storage** | MongoDB 8 as a **single-node replica set** (`rs0`); Redis 7 (link codes, spend counters, BullMQ) | SQLite `ciro_allowance.db` v1 (new, separate from `ciro_chat.db_v1` v19); FlutterSecureStorage for tokens | Keychain (tokens); App Group `UserDefaults` snapshot (for the complication) |
| **Testing** | jest 30 + ts-jest (unit), supertest + `MongoMemoryReplSet` (mongodb-memory-server 11.2) + live Redis (e2e) | flutter_test, bloc_test, mocktail, sqflite_common_ffi | XCTest target `CiroWatch Watch AppTests` (decoding, formatting, `TokenRefresher`), on-device checks |
| **Target Platform** | Linux container (docker compose / ECS) | iOS 14+ (Podfile), Android (parent and child flows; no watch; in scope per spec clarification 2026-11-18) | watchOS 10.0+, companion of Runner (`com.cirochat.zooz.chinaparts.watchkitapp`) |
| **Project Type** | Web service | Mobile app | Watch app + WidgetKit complication |
| **Performance Goals** | Authorization decision ≤ 300 ms p95 server-side (recorded by the SC-004 load test); hard 1.5 s budget inside the issuer's ~2 s window; payouts done by 07:00 Riyadh (FR-030) | Figures update ≤ 5 s after any change while open (FR-090/SC-001) | Figures ≤ 5 s while open (background push); complication midnight reset ≤ 5 min (FR-091) with no network; request sent in < 15 s (SC-002) |
| **Constraints** | Integer halalas only; fail closed (`SERVICE_UNAVAILABLE`); acting user only from the JWT; ledger entries immutable | Offline reads with a "last updated" label; money writes online-only (no queue, no optimistic update); RTL ar/en | No polling in Release; no queued requests offline (FR-073); 2-decimal SAR display |
| **Scale/Scope** | ≤ 10 children per parent; SC-004 load: 1,000 purchases including 100 concurrent pairs; 5 user-facing modules + 1 internal core module, ~30 endpoints | ~14 screens/sheets, 11 Cubits, ~110 translation keys per language | 3 screens + request flow + 4 complication families |

No `NEEDS CLARIFICATION` remains. Everything the brief left open is decided in research.md (R1–R19).

## Constitution Check

*GATE: must pass before Phase 0 research; re-checked after Phase 1 design (see the end of this file).*

Constitution: `.specify/memory/constitution.md` v1.3.0 and `speckit-constitution.md`. They govern **the Flutter app only**. The backend follows the user's rules for this feature, and the watch app is a justified exception (Complexity Tracking).

| Gate | Status | How this plan meets it |
|---|---|---|
| **I. Clean Architecture** | ✅ | `lib/features/family_allowance/{data,domain,presentation}`. Domain entities depend only on `equatable`. `Money` is a plain `int halalas` value object, and all formatting lives in presentation. The existing `payment` feature's presentation-layer entities are left as they are and not extended. |
| **II. Cubit + Equatable + constructor DI** | ✅ | 11 Cubits, every state `Equatable`. `BiometricGateService`, repositories and `SocketService` arrive through the constructor. No `getIt<>()` inside Cubits. Request statuses only move forward (`pending` → terminal), enforced on the server and respected by the cache through `rev`. |
| **III. Offline-first (sqflite; no Hive)** | ✅ (amended 1.4.0) | Reads flow network → SQLite → stream → Cubit (speckit-constitution §8). The DB is a separate `ciro_allowance.db` (R10). Money-moving and settings writes are online-only, with no offline queue and no optimistic write. Amendment 1.4.0 limits III's queue and optimistic-write rules to chat messages and states that money writes are online-only. It is merged in Setup, before any Flutter code (Complexity Tracking #2). The `watchSessionMintedAt` flag goes in SharedPreferences, because FlutterSecureStorage is for credentials only. |
| **IV. Socket.IO singleton, typed callbacks, idempotent** | ✅ | `SocketService` adds 4 events with listener lists; handlers use the **IV-A** `is! Map` / `Map.from` pattern (contracts/socket-events.md). Idempotency comes from the per-child `rev` (dropped if ≤ stored). |
| **IV-C. Token refresh** | ✅ | The phone's `TokenRefreshService` is unchanged. The legacy backend refresh path is unchanged for the phone; the watch gets its own session with the same revocation messages (R8). |
| **V. Teardown / V-A logout order** | ✅ (amended 1.4.0) | All Cubits cancel subscriptions in `close()`. The scanner, timers and controllers are disposed. **V-A gains two steps** (R8): `WatchSessionService.revokeAndClear()` after `PushNotificationService.dispose()`, and `AllowanceLocalDataSource.clearAll()` after `ChatLocalDataSource.clearAllData()`. `clearAll()` empties the tables and emits empty values without closing its streams, so Cubits that follow the cache, such as `FamilyRoleCubit`, reset without any extra V-A step. This is a MINOR amendment 1.3.0 → 1.4.0. It ships in one PR with `speckit-constitution.md` §1 Lifecycle step 4 and §6, the Sync Impact Report and any affected `.specify/templates/*`, and is merged in Setup, before the first logout change (Complexity Tracking #3). |
| **VI. Lints & naming** | ✅ | `flutter analyze` warnings count as errors; snake_case files; no comments that explain *what*. |
| **VII. Error handling** | ✅ | The data layer maps `DioException` + backend `error` codes to `ServerFailure(code)`, `CacheFailure`, `AuthFailure`. Repositories return `Either<Failure, T>`. The presentation layer maps codes to `allowance.errors.<code>` strings and never shows raw messages. |
| **VIII. URL resolution & base URL** | ✅ | Every Dio call uses `AppConstants.apiBaseUrl`; avatars use `UrlUtils.resolveMediaUrl`. The watch receives `apiBaseUrl` in the handoff payload, so nothing is hard-coded. |
| **IX. Message status flow** | N/A | |
| speckit §6 Notifications | ✅ | New `allowance.*` types are handled in `PushNotificationService` (foreground local notification, tap routing). `dispose()` is unchanged and still unregisters all tokens. |
| speckit §9 DI | ✅ | New services are `@lazySingleton`; regenerate with `build_runner`. |

**Backend rules from the brief**:

| Rule | Status | How |
|---|---|---|
| JwtAuthGuard on every endpoint, actor from the JWT | ✅ | Every new controller is class-guarded. Three documented exceptions: dev simulator (JWT **plus** admin key, non-production only), admin reconciliation (admin key), and no webhook route until NymCard (R1). |
| Ownership checked in services; do not copy the cars / car-ownerships / driver-invitations pattern | ✅ | `FamilyAccessService.assertParentOf / assertLinkedChild`. Unit tests cover a stranger, the child acting as parent, and a former parent after unlink. |
| Integer halalas, `currency: "SAR"` | ✅ | DTO `@IsInt`, schema `isSafeInteger`, no floats anywhere (R4). |
| Append-only ledger, idempotency key unique, balances reconcilable | ✅ | data-model §1.2; immutability middleware; nightly reconciliation (R15). |
| Decision on transactions vs no-transactions | ✅ | Replica set + transactions (R2), including the production cut-over runbook (quickstart §6). |

**Gate result: PASS.** Online-only money writes and the new V-A steps are covered by amendment 1.4.0, which is merged in Setup before any code depends on it. The watch app is outside the constitution's scope (Complexity Tracking #1).

## Project Structure

### Documentation (this feature)

```text
specs/026-kids-allowance-watch/
├── spec.md
├── plan.md              # this file
├── research.md          # Phase 0: findings F1–F15, decisions R1–R19
├── data-model.md        # Phase 1: Mongo, Redis, SQLite, Swift models
├── quickstart.md        # Phase 1: run and verify each phase; prod replica-set runbook
├── contracts/
│   ├── rest-api.md
│   ├── socket-events.md
│   ├── push-notifications.md
│   ├── watch-connectivity.md     # method channels + WCSession + watch API usage
│   └── issuer-provider.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code: backend (`../chat-app-backend`, branch `026-kids-allowance-watch`)

```text
src/
├── common/
│   ├── guards/admin-key.guard.ts            # MOVED from modules/reels (reels imports updated)
│   ├── guards/non-production.guard.ts       # NEW
│   ├── ops-alert/{ops-alert.module,ops-alert.service}.ts (+ .spec)  # NEW: `[OPS ALERT]` log + optional OPS_ALERT_WEBHOOK_URL (FR-022, payout failures)
│   └── utils/riyadh-time.util.ts (+ .spec)  # NEW (R5)
├── modules/
│   ├── wallet/                              # NEW: shared Ciro wallet (FR-024)
│   │   ├── schemas/{ledger-account,ledger-entry,reconciliation-report}.schema.ts
│   │   ├── repositories/{ledger-accounts,ledger-entries}.repository.ts   # extend BaseRepository
│   │   ├── ledger.service.ts                # runInTransaction(), post(entry) with guarded $inc
│   │   ├── ledger-health.service.ts         # replica-set boot guard (R2)
│   │   ├── wallet.service.ts / wallet.controller.ts      # GET /wallet/me
│   │   ├── reconciliation.service.ts / reconciliation.controller.ts  # [ADMIN]; other modules register extra checks
│   │   ├── reconciliation.processor.ts      # own queue `ledger-maintenance`, 03:00 Riyadh (R15)
│   │   └── dev/wallet-dev.controller.ts     # [DEV] simulated top-up, run reconciliation
│   ├── family-core/                         # NEW, internal (no controllers): breaks module cycles
│   │   ├── schemas/{family-link,allowance-settings,allowance-request,daily-limit-boost,card,card-transaction,allowance-payout}.schema.ts
│   │   ├── repositories/*.repository.ts
│   │   ├── family-access.service.ts         # ownership checks (unit-tested)
│   │   ├── spend-counter.service.ts         # Redis Lua check-and-increment (R3)
│   │   ├── child-summary.service.ts + allowance-math.ts (+ .spec)   # pure derived values (data-model §3)
│   │   └── allowance-events.service.ts + allowance-notification.templates.ts  # socket + push fan-out
│   ├── family/                              # NEW: link codes, link/unlink, GET /family/me
│   │   ├── family.controller.ts / family.service.ts / link-codes.service.ts
│   │   └── dto/*.dto.ts
│   ├── allowance/                           # NEW: settings, summary, activity, top-up/pull-back, payouts
│   │   ├── allowance.controller.ts / allowance.service.ts / activity-feed.service.ts
│   │   ├── payouts.service.ts / allowance-scheduler.processor.ts   # BullMQ job schedulers (R14)
│   │   ├── dev/allowance-dev.controller.ts  # [DEV] run jobs asOf
│   │   └── dto/*.dto.ts
│   ├── allowance-requests/                  # NEW: create/cancel/approve/decline/expire, boosts
│   ├── cards/                               # NEW
│   │   ├── authorization/decide-authorization.ts (+ .spec)          # pure (R7)
│   │   ├── issuer/{issuer-provider,stub-issuer.provider}.ts          # R6
│   │   ├── card-events.service.ts / card-authorization.service.ts / cards.service.ts / cards.controller.ts
│   │   └── dev/cards-dev.controller.ts      # [DEV] simulate purchase/refund
│   ├── auth/                                # CHANGED (Phase 3): auth_sessions, /auth/device-sessions, typ claim, device-token DTO.
│   │                                        #   The linked-child check reads `family_links` through its own MongooseModule.forFeature.
│   │                                        #   AuthModule must NOT import FamilyCoreModule: FamilyCore → Chat → Auth would be a cycle.
│   ├── notifications/                       # CHANGED: sendToUser, locale, apns-watch platform, apns-watch.client.ts (Phase 3)
│   ├── chat/chat.gateway.ts                 # CHANGED: emitToUser()
│   └── ciro-fuel/wallets/                   # DELETED after migration (R16)
├── scripts/migrate-fuel-wallets.ts          # NEW (R16)
└── app.module.ts                            # CHANGED: Joi env, module registration (dev modules only if NODE_ENV≠production)
test/
├── helpers/replset.ts                       # MongoMemoryReplSet + app bootstrap
├── allowance.e2e-spec.ts                    # US1–US8 happy/edge paths, security checks
├── card-events.e2e-spec.ts                  # concurrency US2-7
└── allowance-load.e2e-spec.ts               # SC-004
docker-compose.local.yml, docker-compose.yml, .env.example   # replica set + new env (quickstart §1)
```

### Source Code: Flutter (this repo)

```text
lib/
├── core/
│   ├── network/socket_events.dart, socket_service.dart        # CHANGED: 4 events, listener lists (IV-A)
│   ├── services/biometric_gate_service.dart                   # NEW (FR-014, local_auth)
│   ├── services/watch_session_service.dart                    # NEW (Phase 3; R8)
│   ├── services/notification_action_service.dart              # NEW (R12)
│   ├── services/push_notification_service.dart                # CHANGED: allowance.* types, channel, routing
│   ├── routing/app_router.dart                                # CHANGED: role-branched /wallet + allowance routes
│   └── theme/app_constants.dart                               # CHANGED: kDevTools, devAdminApiKey (dart-define)
├── features/
│   ├── auth/presentation/bloc/auth_cubit.dart                 # CHANGED: start realtime sync after auth; V-A steps
│   ├── payment/presentation/pages/wallet_home_screen.dart     # CHANGED: real balance (FR-026), children section, hidden dev entry
│   └── family_allowance/                                      # NEW
│       ├── data/
│       │   ├── datasources/allowance_local_data_source.dart   # sqflite ciro_allowance.db v1
│       │   ├── datasources/{family,allowance,allowance_requests,allowance_dev}_remote_data_source.dart
│       │   ├── models/*_model.dart                            # fromJson with Map.from on nested maps
│       │   ├── realtime/allowance_realtime_sync.dart          # SocketService listeners → local DS
│       │   └── repositories/*_repository_impl.dart            # Either<Failure, T>
│       ├── domain/
│       │   ├── entities/{money,family_role,child_summary,allowance_settings,spending_category,activity_item,allowance_request,link_code}.dart
│       │   └── repositories/*.dart
│       └── presentation/
│           ├── bloc/   family_role · parent_wallet · children_list · child_detail · child_settings ·
│           │           requests_inbox · link_child (parent QR) · link_to_parent (child scan) ·
│           │           child_allowance · request_money · allowance_simulator   (cubit + state each)
│           ├── pages/parent/  add_child_qr_page · child_detail_page · child_settings_page ·
│           │                  child_transactions_page · requests_inbox_page · request_sheet
│           ├── pages/child/   child_allowance_home_page · child_transactions_page ·
│           │                  request_money_page · link_to_parent_scan_page · link_confirm_page
│           ├── pages/dev/allowance_simulator_page.dart        # only when kDevTools
│           └── widgets/  allowance_figures_card · children_section · child_tile · activity_tile ·
│                         decline_reason_text · money_text · amount_input (reuses WalletNumpad) ·
│                         category_chips · request_status_chip · last_updated_label · qr_countdown
assets/translations/{en,ar}.json                                # CHANGED: "allowance" block
ios/Runner/{AppDelegate.swift, WatchSessionBridge.swift, NotificationActionBridge.swift, Info.plist}
pubspec.yaml                                                    # CHANGED: + local_auth
test/features/family_allowance/{data,domain,presentation}/…     # NEW
test/core/services/{biometric_gate,watch_session,notification_action}_service_test.dart
```

Route map (all under the existing wallet section; FR-076):

| Route | Who | Screen |
|---|---|---|
| `/wallet` | parent/none → `WalletHomeScreen` (+ "My children"); child → `ChildAllowanceHomePage` | role from the cached `family_state` |
| `/wallet/children/add` | parent | QR + countdown + confirm step |
| `/wallet/children/:childId` | parent | figures, card pause/resume, top-up, pull-back, Pay now, unlink |
| `/wallet/children/:childId/settings` · `/transactions` | parent | |
| `/wallet/children/requests` · `/wallet/children/requests/:requestId` | parent | inbox · approve / partial / decline sheet |
| `/wallet/allowance/transactions` · `/request` · `/link` | child | |
| `/wallet/dev/allowance-simulator` | dev builds only | FR-060–062 |

The brief puts the parent screens "inside the existing wallet section" and the code in `lib/features/family_allowance/`. Both hold: the pages live in the new feature, and the wallet section reaches them through routes and an embedded `ChildrenSection`. They reuse `WalletBalanceCard` styling, `WalletNumpad`, `WalletTransactionTile` visuals and `AppColors`.

### Source Code: watchOS (`ios/CiroWatch/`, copied from `../CiroWatch`)

```text
ios/CiroWatch/
├── Shared/      AllowanceModels.swift (halalas, server figures, nextDay) · SnapshotStore.swift (v2 key) · CiroTheme.swift
├── App/
│   ├── CiroWatchApp.swift            # @WKApplicationDelegateAdaptor for push
│   ├── AllowanceStore.swift          # unchanged API, error/offline state, lastUpdated
│   ├── AllowanceService.swift        # protocol + MockAllowanceService (previews/tests only)
│   ├── Networking/{APIClient,APIAllowanceService,TokenRefresher}.swift
│   ├── Auth/{KeychainTokenStore,PhoneSessionReceiver}.swift   # WCSessionDelegate
│   ├── Push/WatchAppDelegate.swift   # register, didRegister → POST /auth/device-token, didReceiveRemoteNotification
│   └── Views/{HomeView,TransactionsView,RequestMoreFlow,SignedOutView}.swift
├── Complication/CiroComplication.swift   # second timeline entry from server nextDay
├── Resources/{ar,en}.lproj/Localizable.strings
└── Tests/  (CiroWatch Watch AppTests)
```

Xcode targets inside `ios/Runner.xcodeproj` (research R19): **CiroWatch Watch App** (`com.cirochat.zooz.chinaparts.watchkitapp`, watchOS 10.0, Push Notifications + Background Modes → Remote notifications, App Group `group.com.cirochat.zooz.chinaparts.watch`) and **CiroComplication** (widget extension embedded in the watch app, same App Group). Watch xcconfigs include `Flutter/Generated.xcconfig` so versions match Runner.

**Structure Decision**: the backend gets new NestJS modules under the existing `src/modules`. The Flutter app gets one new feature folder following constitution I. The watch app lives next to Runner in `ios/` so the Xcode targets and sources are versioned together.

## Delivery Phases (each testable on its own)

### Phase 1: Backend core + stub purchases

Can be tested with curl and jest alone; no app is needed.

| Step | Scope | Spec coverage |
|---|---|---|
| 1.1 | Replica set in both compose files; `test/helpers/replset.ts`; Joi env; move `AdminKeyGuard`; `NonProductionGuard`; `riyadh-time.util`; `OpsAlertService` | R2, R5, FR-022 |
| 1.2 | `wallet`: accounts, entries (immutable), `LedgerService.runInTransaction/post`, `GET /wallet/me`, dev top-up, `LedgerHealthService` | FR-020–024, FR-026, FR-061 |
| 1.3 | `family-core` + `family`: link codes (Redis + Lua), preview/claim/confirm, `GET /family/me`, unlink transaction, `FamilyAccessService` | US1, US8, FR-001–008 |
| 1.4 | `allowance`: settings (validation US1-6), `ChildSummary` + `allowance-math`, activity feed, top-up/pull-back with `Idempotency-Key` | US6, US7, FR-010–013, FR-058, FR-080 |
| 1.5 | `cards`: `decideAuthorization`, `SpendCounterService`, `CardEventsService`, stub provider, pause/resume, dev purchase/refund | US2, FR-040–045, FR-059, FR-060/062 |
| 1.6 | `allowance-requests`: create/cancel/approve (partial)/decline, boosts, expiry job + sweep | US5, FR-050–057 |
| 1.7 | Payouts: scheduler, fan-out, idempotency, Pay now, reminders, dev `jobs/run`. When the last same-morning retry fails, the payout becomes `failed` / `SERVICE_UNAVAILABLE`, the parent gets Pay now, and an ops alert is raised | US3, FR-030–036, SC-006 |
| 1.8 | Realtime: `ChatGateway.emitToUser`, `PushService.sendToUser` + `locale`, templates | FR-075, FR-081, FR-090 |
| 1.9 | Reconciliation on the wallet module's own scheduler + admin endpoint + ops alert on mismatch; Fuel wallet migration script; delete `ciro-fuel/wallets` | FR-022, FR-024/025, SC-005, SC-011 |

**Exit criteria**:
- `npm test` passes, apart from the pre-existing `cars.controller.spec.ts` failure (F7).
- `test:e2e` passes, including US2-7 concurrency and the SC-004 load spec.
- quickstart §2 passes end to end.
- Reconciliation reports `ok` after the load run.
- Unit suites exist for the authorization decision, ledger invariants, payout idempotency and ownership checks.

### Phase 2: Flutter parent and child (against the Phase 1 backend)

| Step | Scope |
|---|---|
| 2.1 | Core: socket events + listener lists, `BiometricGateService` + `local_auth` + `NSFaceIDUsageDescription`, translations scaffold, `kDevTools` |
| 2.2 | Data layer: `AllowanceLocalDataSource` (v1 schema, streams, rev guard), remote data sources, models, repositories, `AllowanceRealtimeSync` |
| 2.3 | Role branching on `/wallet`; `ParentWalletCubit` → real balance card (FR-026) |
| 2.4 | Parent: add-child QR (countdown, `familyLinkClaimed`, confirm), children list, child detail (pause/resume, top-up, pull-back, Pay now, unlink), settings form, transactions, requests inbox + sheet (full, partial, note ≤ 140, per-purchase warning) |
| 2.5 | Child: scan to link (`mobile_scanner`) + confirm, home (available today / left this month / balance + "last updated"), transactions with decline reasons, read-only limits, request more / cancel |
| 2.6 | Push: `allowance.*` handling and routes; iOS category `ALLOWANCE_REQUEST` + `NotificationActionBridge` + `NotificationActionService`. On Android a tap opens the request sheet, where Approve and Decline are one tap away (FR-053) |
| 2.7 | Dev simulator page (purchase, N simultaneous purchases, refund, parent top-up) |
| 2.8 | Logout: `AllowanceLocalDataSource.clearAll()`, which empties the tables and emits empty values (role `none`) without closing its streams, so the singleton works for the next login and cache-driven Cubits reset themselves (V-A as amended in Setup) |

**Exit criteria**:
- `flutter analyze` is clean and `flutter test` passes (Cubit tests with `bloc_test`, local DS with `sqflite_common_ffi`, model parsing with `Map<dynamic, dynamic>` fixtures that prove IV-A).
- quickstart §3 manual script passes on iOS and Android.
- SC-007 and SC-008 timings recorded.

### Phase 3: Watch app against the real backend

| Step | Scope |
|---|---|
| 3.1 | Backend: `auth_sessions`, `POST/DELETE /auth/device-sessions` (linked-child check reads `family_links` directly, no `FamilyCoreModule` import), session-aware refresh, `typ: 'refresh'` hardening, device-token DTO + `apns-watch` + `ApnsWatchClient`. Revoking a watch session (replace, logout, unlink) also deletes that user's `apns-watch` tokens |
| 3.2 | Copy the starter into `ios/CiroWatch/`; create both targets in Xcode; version xcconfig; `xcodebuild` + `flutter build ios` both pass |
| 3.3 | Runner `WatchSessionBridge` + Flutter `WatchSessionService` (mint on child role, `onWatchRequestedTokens`); V-A step `revokeAndClear()`, already allowed by the 1.4.0 amendment merged in Setup |
| 3.4 | Watch networking: Keychain store, `TokenRefresher`, `APIClient`, `APIAllowanceService`; `PhoneSessionReceiver`; signed-out state |
| 3.5 | Watch behaviour fixes from R11 (server figures, 2 decimals, statuses, decline reasons, presets 5/10/20/50 + crown, server max, last-updated, allow requests while paused) |
| 3.6 | Push: register → `apns-watch` token; background handler → refresh + complication reload; `#if DEBUG` fallback refresh |
| 3.7 | Complication `nextDay` entry; XCTest target |

**Exit criteria**:
- quickstart §4 passes on a paired device: handoff, request with the phone's Bluetooth off (SC-002), update ≤ 5 s while open (SC-001), measured both with the phone app in the foreground and in the background (Risk #11), midnight reset (FR-091), revocation on phone logout.
- `xcodebuild` passes for the watch scheme, and so does `flutter build ios`.

Dependencies: Phase 2 needs Phase 1. Phase 3 needs Phase 1, plus Phase 2's child role and linking to produce a child session. Inside Phase 1, steps 1.2 → 1.3 → (1.4 ∥ 1.5 ∥ 1.6) → 1.7 → 1.8/1.9.

## Risks & Open Items

| # | Risk / item | Mitigation |
|---|---|---|
| 1 | **Production MongoDB cut-over** to a replica set needs a short maintenance window (F3). | Runbook in quickstart §6 with backup and rollback. The ledger boot guard turns money features off rather than running without transactions. Schedule before the Phase 1 deploy. |
| 2 | Brief said "hand the phone's tokens to the watch"; that would log one device out (F4). | Separate watch session for the same child (R8). **Flagged for product/security sign-off.** |
| 3 | Visible notifications reach the watch only through iPhone mirroring; with the phone off, the watch updates its figures but shows no banner (R9). | Now stated in spec FR-075 (clarification 2026-11-18). Follow-up option recorded. |
| 4 | Notification action buttons depend on intercepting `userNotificationCenter(_:didReceive:)` alongside firebase_messaging. | Native bridge calls `super`; a body tap gives the 2-tap fallback (SC-003 still met). |
| 5 | `flutter run` can fail to choose a destination once a watch target exists. | Run the watch scheme from Xcode (R19); CI builds both with `xcodebuild` / `flutter build ios`. |
| 6 | APNs key provisioning (team `TY73VN2JFG`) and background push budget. | Push disabled cleanly if env unset; foreground and activation refresh still work; DEBUG fallback for development. |
| 7 | Staging app builds embed `DEV_ADMIN_API_KEY` for the simulator. | Staging-only key; the backend removes `/dev/*` in production (R18). |
| 8 | No account-deletion endpoint exists (F10). | `FamilyService.handleAccountDeletion(userId)` hook + unit tests; wiring it is the delete-account feature's job. |
| 9 | Fuel legacy `balance` unit assumed to be halalas. | `--dry-run` report + Fuel team confirmation before `--apply`; non-integer values abort (R16). |
| 10 | Pre-existing: refresh tokens accepted as access tokens (F5). | `typ` claim + strategy check (Phase 3.1). Tokens minted earlier keep working until they rotate. |
| 11 | Watch freshness (FR-090/SC-001) relies on priority-5 background APNs pushes, whose timing Apple does not guarantee. While the phone app is in the background its socket is off, so the WatchConnectivity refresh hint is not sent either. | Activation refresh plus background push. Validation measures SC-001 with the phone app both in the foreground and in the background. If it misses, the follow-up is a capped refresh while the watch app is on screen. That relaxes "no polling", so it needs product sign-off. |
| 12 | Ops alerts depend on someone watching them. | `OpsAlertService` always logs `[OPS ALERT]` and posts to `OPS_ALERT_WEBHOOK_URL` when it is set. The production webhook target is a release sign-off item. |

## Constitution Check: post-design re-evaluation

Re-checked against data-model.md and the contracts:
- No new storage engine on the phone beyond those approved (sqflite, secure storage). The watch's Keychain and App Group are native and outside the constitution's scope.
- Every socket handler in contracts/socket-events.md uses the IV-A pattern, and nested maps are parsed the same way.
- The Cubit list keeps one responsibility per Cubit.
- The logout amendment is fully specified (order, timeouts, owner). It is merged in Setup, together with the principle III clause, before any code that depends on it.
- No new module cycle: `AuthModule` reads `family_links` directly instead of importing `FamilyCoreModule`, because `ChatModule` already imports `AuthModule`.
- No gate changed status. **PASS**, with Complexity Tracking items 1–3 below.

## Complexity Tracking

| Violation / added complexity | Why needed | Simpler alternative rejected because |
|---|---|---|
| 1. **Native watchOS app outside Flutter and outside the constitution** | FR-072/073: complication + phone-free requests. Flutter cannot target watchOS. | A phone-only experience fails FR-072/073. Mirroring phone notifications alone gives no figures or requests on the watch. |
| 2. **Money and settings writes are online-only (no offline queue, no optimistic write)**. Constitution III's queue and optimistic-write rules are limited to chat messages by amendment 1.4.0, merged in Setup | Replaying a stale approval or top-up later is unsafe. FR-073 forbids silent queueing; FR-056 allows one answer only; balances must come from the server. | Queue + replay could pay twice or answer an expired request. Optimistic balances would show money the server may reject. |
| 3. **Constitution V-A logout sequence gains two steps** (amendment 1.3.0 → 1.4.0, merged in Setup before the first logout change) | The watch keeps its own session (R8) that must die on logout; the allowance cache must be wiped. | Relying only on `DELETE /auth/device-token` leaves the watch's refresh token valid. Not clearing the cache leaks the previous user's money data. |
| 4. Backend: **MongoDB single-node replica set** (local + production) | FR-023/042 need atomic multi-document movements (R2). | The no-transaction journal + sweeper briefly breaks FR-023 and triples the failure paths to test. |
| 5. Backend: **per-device auth sessions** | One rotating refresh token per user makes the phone and watch log each other out (F4). | Sharing the token family races and breaks when the devices are apart. Proxying through the phone breaks FR-073. |
| 6. Backend: **6th module `family-core`** beyond the five requested | `cards`, `allowance`, `allowance-requests` and `family` all need the same schemas, ownership checks, counter, summary and event fan-out. Without a shared core they import each other in a cycle. | `forwardRef` chains across four modules hide the dependency graph and make tests heavier. |
| 7. Endpoints without `JwtAuthGuard`: `/admin/ledger/reconciliation` (admin key) | FR-022 alerts go out through `OpsAlertService`. Operators then need a view of the reconciliation reports that works without a user session. | Logs alone are not queryable, and putting a user JWT on an ops endpoint would give every user a path to it. |
