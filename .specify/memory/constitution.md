<!--
Sync Impact Report:
- Version change: 1.5.0 → 1.6.0 (MINOR: V-A gains one logout step; no existing code becomes
  non-compliant because Ciro Fuel's cache does not exist yet)
- Modified principles:
  - V-A. Global Logout Sequence: 8 → 9 steps. Added FuelLocalDataSource.clearAll() after
    AllowanceLocalDataSource.clearAll() and before AuthLocalDataSource.deleteTokens(). Step 8 MUST
    NOT close the data source's streams. Implements 027-ciro-fuel (research R18).
- Templates and docs:
  - ✅ updated: speckit-constitution.md (§1 Lifecycle step 4)
  - ✅ checked, no change needed: .specify/templates/plan-template.md (Constitution Check V does
    not list the individual logout steps)
- Version change: 1.4.0 → 1.5.0 (MINOR: an existing rule now covers one more kind of write;
  no existing code becomes non-compliant, because no such writes exist yet)
- Modified principles:
  - III. Data Storage: Offline-First: "Online-Only Writes (money)" now also covers the writes a
    payment depends on, not just the one that charges, with Ciro Fuel's dashboard scan, pump
    photo and checkout as the example. One rationale sentence added. Prompted by feature
    027-ciro-fuel. Fuel checkout was already covered (it moves money); the scan and photo steps
    were not, because they don't move money themselves.
- Reviewed for 027-ciro-fuel, no change needed:
  - Camera and NFC capture: resource cleanup is principle V; showing evidence photos is VIII;
    sending them is the amended III rule. Permissions, live-only capture and retakes are spec
    requirements, not principles. The camera is already used by three features without a rule.
  - V-A logout order: unchanged. If 027's plan adds a fuel local cache, it MUST add its clear
    step to V-A by amendment first (plan-template Constitution Check V).
- Added sections: none
- Removed sections: none
- Templates and docs:
  - ✅ updated: .specify/memory/constitution.md (this file)
  - ✅ updated: speckit-constitution.md (§8 online-only money writes)
  - ✅ updated: .specify/templates/plan-template.md (Constitution Check III)
  - ✅ checked, no change needed: .specify/templates/spec-template.md,
    .specify/templates/tasks-template.md, .specify/templates/checklist-template.md
  - ✅ not present: .specify/templates/commands/
- Deferred TODOs:
  - RATIFICATION_DATE for v1.0.0 preserved as 2026-04-23 (original)
-->

# Ciro Chat App Constitution

This document is the absolute source of truth for architectural, structural, and
behavioral patterns within the Ciro Chat App codebase. All AI assistants and human
developers MUST adhere strictly to these rules. Where this document conflicts with any
other file (README, comments, PR description), this document wins.

The `speckit-constitution.md` at the repository root is a complementary runtime quick-
reference (auth flows, socket event catalogue, URL rules). This document governs
structure and process; that file governs implementation invariants. Both MUST stay
consistent.

## Core Principles

### I. Strict Clean Architecture

The project enforces Clean Architecture to ensure separation of concerns, testability,
and independence from UI frameworks. Each feature MUST be encapsulated in its own
directory, strictly divided into three layers:

- **Presentation** (`presentation/`): UI pages/widgets + BLoC (Cubit). Widgets MUST NOT
  contain business logic.
- **Domain** (`domain/`): Entities and abstract repositories. MUST NOT depend on Flutter,
  external packages (except `equatable`), or other layers.
- **Data** (`data/`): Models (DTOs), datasources (local/remote), repository
  implementations.

#### Feature Folder Structure

```text
lib/
  core/
    di/
    error/
    network/
    routing/
    services/
    theme/
    utils/
  features/
    [feature_name]/
      data/
        datasources/
        models/
        repositories/
      domain/
        entities/
        repositories/
      presentation/
        bloc/
        pages/
        widgets/
```

### II. State Management: flutter_bloc (Cubit)

- **Cubit over Bloc**: Use `Cubit` unless complex stream transformations require `Bloc`.
- **State Classes**: MUST extend `Equatable`. Equality is used by `BlocBuilder` to
  suppress redundant rebuilds.
- **Single Responsibility**: Each Cubit manages one feature or logical UI unit.
- **Dependency Injection**: Dependencies MUST arrive via constructor injection (`get_it` +
  `injectable`). Cubits MUST NOT call `getIt<>()` internally except for cross-cutting
  singletons explicitly listed in `core/di/`.
- **State Promotion Rule**: Status fields (e.g. `MessageStatus`) MUST only move
  forward — never regress. Compare weights before emitting.

### III. Data Storage: Offline-First

The app MUST function without a network connection. SQLite is the UI's data source;
network data flows into SQLite first, and streams deliver it to the UI.

| Storage Engine | Approved Use |
|---|---|
| **sqflite** | Relational, heavily-queried data: Messages, Rooms, Contacts |
| **FlutterSecureStorage** | Sensitive credentials: access token, refresh token, userId, phone |
| **SharedPreferences** | Lightweight boolean flags and user preferences (mute/lock per room) |

> **Hive is NOT used in this project.** Do NOT introduce it.

**Offline Queue (chat messages)**: Chat messages written offline MUST be saved locally
with `pending` status and replayed via `syncPendingMessages` on reconnect.

**Deduplication**: `saveMessage` uses `INSERT OR REPLACE` with `ConflictAlgorithm.ignore`
on `clientMessageId`. The `onNewMessage` handler MUST also check in-memory state for
duplicates before saving.

**Optimistic Writes (chat messages)**: Every chat send method saves an optimistic
`pending` bubble to SQLite BEFORE any network call. On success, patch via
`updateMessageMedia`. On failure, update status to `error` and surface a retry option.

**Online-Only Writes (money)**: Writes that move money or change money controls MUST
run only while online. This covers top-ups, pull-backs, "Pay now", money requests and
their answers, allowance settings, and card pause/resume. It also covers the writes a
payment depends on, not just the one that charges. In Ciro Fuel, that means the dashboard
scan and the pump photo as well as checkout.
- They MUST NOT be queued offline and MUST NOT be written optimistically.
- When offline, the UI MUST tell the user the action needs a connection.
- Their results reach SQLite only from the server's response or a socket event.
- Reads for these features still follow the offline-first rules above.

*Rationale*: replaying a stale approval or top-up later could pay twice or answer a
request that has already expired, and an optimistic balance could show money the server
then rejects. A verification step replayed later, or shown as passed before the server
checks it, could approve a payment on evidence that no longer holds.

### IV. Real-Time Communication: Socket.IO

- **Singleton**: One `SocketService` instance, managed by `get_it`.
- **Transport**: WebSocket only (`setTransports(['websocket'])`). SSE/polling MUST NOT
  be enabled.
- **Auth**: Token passed via `setAuth({'token': token})`, NOT the Authorization header.
- **Lifecycle**: Connect immediately after auth verification; disconnect on
  `AppLifecycleState.paused` / `detached` / logout. Reconnect on `resumed` if not
  connected.
- **Event Delegation**: `SocketService` exposes typed callbacks (e.g. `onNewMessage`).
  MUST NOT contain UI or business logic.
- **Idempotency**: The frontend MUST handle duplicate events gracefully (dedup on
  `clientMessageId`).

#### IV-A. Socket.IO Map Type-Safety Rule (Critical)

> This rule was established after two confirmed production incidents where silent
> `_CastError` exceptions caused `messageSent` and `userTyping` events to be silently
> dropped.

Socket.IO-client Dart delivers event payloads as **`Map<dynamic, dynamic>`**, NOT
`Map<String, dynamic>`. The following patterns MUST NOT appear in any socket event
handler:

```dart
// ❌ FORBIDDEN — both throw silent _CastError at runtime
data as Map<String, dynamic>
data is Map<String, dynamic>
```

The correct pattern for every `_socket?.on(...)` handler:

```dart
// ✅ REQUIRED
if (data == null || data is! Map) return;
final map = Map<String, dynamic>.from(data);
final value = map['key']?.toString();
```

#### IV-B. Presence System

- The backend marks a user **online** in `handleConnection` and **offline** in
  `handleDisconnect`.
- On connect, the backend MUST broadcast `userStatus { userId, isOnline: true }` to all
  of the user's room members. On disconnect, broadcast `userStatus { userId, isOnline: false }`.
- The Flutter `onUserStatusChanged` callback updates `chat_sessions` in SQLite.
- Do NOT add a mutable `isOnline` field to any Flutter singleton — the backend is the
  single source of truth.

#### IV-C. Token Refresh Lifecycle

| Trigger | Actor | Behaviour |
|---|---|---|
| HTTP 401 response | `DioClient` interceptor | Delegates to `TokenRefreshService.refreshTokens()`; retries original request with new token |
| Socket connect error / disconnect with JWT reason | `SocketService._handleTokenRefresh` | Delegates to `TokenRefreshService.refreshTokens()`; reconnects socket on success |
| App start (token near expiry, < 5 min) | `AuthCubit._proactiveTokenRefreshIfNeeded` | Decodes JWT `exp`, delegates to `TokenRefreshService` |
| Any refresh failure | All actors | MUST call `TokenRefreshService.refreshTokens()`. Only `RevocationException` (HTTP 401 with message `"Refresh token revoked"` or `"Invalid or expired refresh token"`) triggers `deleteTokens()` + `globalOnUnauthorizedRedirect?.call()`. All other failures (network error, timeout, 5xx, any other 401 message) retry indefinitely with exponential backoff (2s → 60s cap) handled inside the service. |

`globalOnUnauthorizedRedirect` is declared in `dio_client.dart`. Import it with
`show globalOnUnauthorizedRedirect` to avoid the full DioClient dependency.
`TokenRefreshService` is a `@lazySingleton` in `lib/core/services/`; it coalesces
concurrent callers behind a `Completer<String>` so at most one refresh is in
flight per device at any time.

### V. Memory Leak Prevention & Logout Teardown

- **StreamSubscription**: ALL subscriptions MUST be `.cancel()`ed in `close()` /
  `dispose()`.
- **Controllers**: All `TextEditingController`, `ScrollController`, etc. MUST be
  disposed in `dispose()`.
- **Async Gap Safety**: Check `if (!mounted) return;` before calling `setState` or
  using `BuildContext` after any `await`.
- **Typing Timers**: `ChatCubit` MUST cancel all `_typingTimer` and
  `_incomingTypingTimers` entries in `close()`.

#### V-A. Global Logout Sequence (Mandatory Order)

```
1. ChatCubit.reset()
2. CallCubit.reset()
3. SocketService.disconnect()
4. PushNotificationService.dispose()      ← cancels subscriptions + unregisters FCM token
5. WatchSessionService.revokeAndClear()   ← revokes the watch session + clears the watch
6. ChatLocalDataSource.clearAllData()
7. AllowanceLocalDataSource.clearAll()    ← empties the allowance cache
8. FuelLocalDataSource.clearAll()         ← empties the Ciro Fuel cache and evidence files
9. AuthLocalDataSource.deleteTokens()
```

Deviating from this order risks race conditions (e.g. push arriving after token cleared).

- **Step 5** calls `DELETE /auth/device-sessions/watch`, so it MUST run while the access
  token is still stored. It is best-effort: it MUST time out after 3 s, log any error, and
  let logout continue. On platforms without a watch (Android) it does nothing.
  *Rationale*: the watch holds its own refresh token, and only a server-side revoke ends it
  when the watch is off or out of range.
- **Steps 7 and 8** MUST NOT close the data source's streams. The data source is a singleton
  that the next login in the same process reuses. Cubits that follow the cache reset themselves
  when it emits empty values, so they need no extra step here.

#### V-B. Push Notification Teardown

`PushNotificationService.dispose()` MUST:
1. Cancel `_tokenRefreshSub`, `_foregroundSub`, `_notificationTapSub`.
2. Call `DELETE /auth/device-token` to unregister the FCM token server-side.
3. Call `FirebaseMessaging.instance.deleteToken()` to invalidate at Firebase.
4. Call `_localNotifications.cancelAll()` to clear pending banners.

### VI. Code Formatting & Dart Lints

- **Strict Linting**: `flutter_lints` is the baseline; all warnings are treated as
  errors in CI.
- **Immutability**: Prefer `const` constructors and `final` variables.
- **Naming**: `PascalCase` for classes, `camelCase` for methods/variables,
  `snake_case` for files and folders.
- **Comments**: Default to no comments. Add one only when the WHY is non-obvious (a
  hidden constraint, workaround for a specific bug, subtle invariant). Never describe
  WHAT the code does.

### VII. Error Handling

- **Structured Errors**: The Data layer MUST catch exceptions and map them to domain
  `Failure` subclasses (`ServerFailure`, `CacheFailure`, `AuthFailure`).
- **Return Types**: Repository methods MUST return `Either<Failure, T>` (using
  `fpdart`).
- **User Feedback**: Presentation layer listens for error states and displays user-
  friendly `SnackBar`s or `Dialog`s. Raw exception messages MUST NOT be shown to users.
- **Silent Failures**: Fire-and-forget operations (e.g. contact sync) MUST log errors
  with `debugPrint` and NOT emit error states that disrupt the UI.

### VIII. Media Handling & URL Resolution

#### VIII-A. URL Resolution (Non-Negotiable)

All media URLs from the backend may be relative paths (e.g. `/uploads/file.mp4`).

- ALWAYS resolve via `UrlUtils.resolveMediaUrl(url)` or `Message.resolvedFileUrl`.
- NEVER concatenate `AppConstants.apiBaseUrl + fileUrl` manually.
- If the URL is already absolute (`http`/`https` prefix), `resolveMediaUrl` returns
  it unchanged.

#### VIII-B. Base URL Source

```dart
AppConstants.apiBaseUrl   // single source; reads from dotenv .env file first,
                          // then --dart-define=API_URL, then hardcoded default
```

Update the `.env` file in the project root to change the base URL for development. The
`.env` file is loaded via `flutter_dotenv` in `main()` before any other initialization.
NEVER hardcode a URL string outside `AppConstants`.

#### VIII-C. Image & Video Rendering

| Media Type | Widget | Rule |
|---|---|---|
| Remote image | `CachedNetworkImage` | NEVER `Image.network` |
| Remote video | `DefaultCacheManager().getSingleFile(url)` → `VideoPlayerController.file` | NEVER `VideoPlayerController.networkUrl` — it re-downloads on every open |
| Local image | `Image.file(File(path))` | From `metadata['localPath']` |
| Local video | `VideoPlayerController.file(File(path))` | From `metadata['localPath']` |

While a video is initializing (async `VideoPlayerController.initialize`), display the
thumbnail from `metadata['localThumbPath']` or `metadata['thumbnailUrl']` with a spinner
overlay. NEVER show a blank `CircularProgressIndicator` with no visual context.

### IX. Message Status Flow

#### IX-A. Status Enum (strictly ordered, no regression)

```
pending (0) → sent (1) → delivered (2) → read (3) | error (-1)
```

`handleMessageStatusUpdate` enforces this via weight comparison. A status update MUST be
ignored if the incoming weight ≤ the current weight.

#### IX-B. Sender-Side Transitions

| Socket Event Received | Transition |
|---|---|
| `messageSent` (server ACK) | `pending → sent` |
| `messageDelivered` (recipient device ACK) | `sent → delivered` |
| `messageRead` (recipient opened message) | `delivered → read` |
| Upload failure | `pending → error` |

#### IX-C. Recipient-Side Obligations

1. On `receiveMessage` / `newMessage`: save as `delivered`, emit `markDelivered`
   immediately.
2. If `incoming.roomId == _activeRoomId`: emit `markRead` AND call
   `updateMessageStatus(incoming.clientMessageId, MessageStatus.read)`. Use
   `clientMessageId`, NOT `id` (the MongoDB ID).
3. On room open (`markRoomMessagesRead`): mark ALL messages where
   `senderId != currentUserId` AND `status ∈ {sent, delivered}` as `read`. MUST include
   `sent` status — REST-synced messages arrive as `sent` and would otherwise never be
   acknowledged.

#### IX-D. Pending Message Replay

`syncPendingMessages` MUST skip media messages where `fileUrl` is null/empty (still
uploading). After upload completes, `updateMessageMedia` sets `fileUrl`, making the
message eligible for replay on the next reconnect cycle.

## Governance

This Constitution supersedes all other practices. Amendments require:
1. A PR updating this file and the `speckit-constitution.md` quick-reference together.
2. The Sync Impact Report (HTML comment at top of this file) updated to reflect all
   changes.
3. Any affected `.specify/templates/*.md` files updated in the same PR.
4. Version incremented per semantic versioning: MAJOR for incompatible removals,
   MINOR for additions, PATCH for clarifications.

All PRs and reviews MUST include a Constitution Check (see `plan-template.md`).

**Version**: 1.6.0 | **Ratified**: 2026-04-23 | **Last Amended**: 2026-12-06
