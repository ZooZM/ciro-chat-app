# Native Bridge Contract: iPhone ⇄ Watch, Notification Actions (026)

Two Flutter method channels, implemented as in-app plugins in `ios/Runner/` and registered in `AppDelegate.didFinishLaunching` with `XxxBridge.register(with: self.registrar(forPlugin: "XxxBridge")!)`. Runner uses the UIScene lifecycle (research F14), so plugin registration is the supported way to reach a binary messenger. Android implements both channels as no-ops that return `isSupported: false` / `[]`.

---

## 1. Flutter ⇄ Runner: `ciro/watch_session`

Dart side: `WatchSessionService` (`lib/core/services/watch_session_service.dart`, `@lazySingleton`).

| Method (Dart → native) | Arguments | Returns | Native behaviour |
|---|---|---|---|
| `getState` | — | `{ isSupported, isPaired, isWatchAppInstalled, isReachable, activationState }` | Reads `WCSession.default` |
| `sendTokens` | `{ accessToken, refreshToken, userId, apiBaseUrl }` | `bool` (queued) | `updateApplicationContext({ v: 1, kind: "tokens", …, issuedAt })` |
| `clear` | — | `bool` | `updateApplicationContext({ v: 1, kind: "clear", issuedAt })`. Overwrites any context that still holds tokens. |
| `sendRefreshHint` | `{ childId, rev }` | `bool` | If `isReachable`: `sendMessage({ type: "refreshHint", rev }, replyHandler: nil)`; else no-op |

| Callback (native → Dart, `invokeMethod`) | Arguments | Dart behaviour |
|---|---|---|
| `onWatchRequestedTokens` | — | If the role is `child` → `POST /auth/device-sessions` → `sendTokens`. Otherwise → `clear`. |
| `onWatchStateChanged` | same map as `getState` | If the watch app was just installed and the role is `child` → mint and send tokens |

When the phone mints and sends watch tokens:
1. After the child role is confirmed: on link (`allowanceUpdated{reason:"linked"}`) or app start with role `child`, if `isPaired && isWatchAppInstalled` and no watch session was minted on this install. A flag is kept in `SharedPreferences` under key `watchSessionMintedAt`. Constitution III puts flags in SharedPreferences and keeps FlutterSecureStorage for credentials.
2. When the watch asks (`onWatchRequestedTokens`).
3. Never for `role != child`.

**Logout (constitution V-A amendment, research R8)**: `WatchSessionService.revokeAndClear()` = `DELETE /auth/device-sessions/watch` (3 s timeout, errors logged) → `clear`, then delete `watchSessionMintedAt`. **Unlink** revokes the watch session server-side as well, inside `FamilyService.unlink`. Revoking a watch session also deletes the user's `apns-watch` tokens on the server. On unlink, this happens after the final refresh push.

## 2. Runner ⇄ Watch: `WCSession` payloads

| Direction | API | Payload | Receiver behaviour |
|---|---|---|---|
| phone → watch | `updateApplicationContext` | `{ "v": 1, "kind": "tokens", "accessToken", "refreshToken", "userId", "apiBaseUrl", "issuedAt": <epoch ms> }` | Write all four to the Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, service `com.cirochat.zooz.chinaparts.watch.auth`). Ignore it if `issuedAt` ≤ the stored `issuedAt`. Then `store.refresh()` and register for remote notifications. |
| phone → watch | `updateApplicationContext` | `{ "v": 1, "kind": "clear", "issuedAt" }` | Delete the Keychain items, `SnapshotStore.clear()`, reload the complication, show the "Open Ciro on your iPhone" state. |
| phone → watch | `sendMessage` | `{ "type": "refreshHint", "rev": 45 }` | If `rev` > the snapshot `rev` → `store.refresh()` |
| watch → phone | `sendMessage` | `{ "type": "requestTokens" }` | Runner forwards `onWatchRequestedTokens` to Dart. If the Flutter engine is not running, the message is dropped and the watch retries the next time it is opened. |

Transport security: WatchConnectivity traffic is encrypted between paired devices. Tokens never sit in the App Group container or `UserDefaults`, only in the watch Keychain.

## 3. Runner → Flutter: `ciro/notification_actions`

Dart side: `NotificationActionService` (`lib/core/services/`). Native side: `NotificationActionBridge`. It registers the `ALLOWANCE_REQUEST` category (see [push-notifications.md](push-notifications.md)). In `AppDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:)` (overriding the `FlutterAppDelegate` method and calling `super` afterwards), it buffers `{ actionId, categoryId, data: userInfo["requestId"/"childId"] }` when `actionIdentifier` is `APPROVE_FULL` or `DECLINE`.

| Method | Direction | Payload |
|---|---|---|
| `takePendingActions` | Dart → native | returns `[{ actionId, requestId, childId }]` and empties the buffer. Called once after auth is verified (cold start). |
| `onAction` | native → Dart | `{ actionId, requestId, childId }` (warm app) |

All maps crossing the channel are read on the Dart side with `Map<String, dynamic>.from(x as Map)` after an `is Map` check (same rule as IV-A).

## 4. Watch app ⇄ backend (direct, no phone needed: FR-073)

`APIAllowanceService` (URLSession `async/await`; JSON with the `{ success, data }` envelope unwrapped; headers `Authorization`, `Accept: application/json`, `ngrok-skip-browser-warning: true`):

| Starter method | Endpoint |
|---|---|
| `fetchSummary()` | `GET /allowance/me/summary` |
| `fetchTransactions()` | `GET /allowance/me/transactions?limit=30` |
| `requestMore(amountHalalas:reason:)` | `POST /allowance-requests` `{ amountHalalas, reason, source: "watch" }` |
| `cancelRequest(id:)` *(new)* | `POST /allowance-requests/{id}/cancel` |
| `registerPushToken(_:)` *(new)* | `POST /auth/device-token` `{ token, platform: "apns-watch", locale }` |
| token refresh | `POST /auth/refresh` `{ refreshToken }` through the `TokenRefresher` actor: one refresh in flight; only the two revocation messages clear the Keychain; anything else retries with backoff 2 s → 60 s |

Offline (`URLError.notConnectedToInternet` etc.): `fetch*` keeps the snapshot and shows "Updated <relative time>" (FR-074). `requestMore` fails immediately with "Can't send without a connection" and **is not queued** (FR-073).
