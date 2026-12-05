# Push Notification Contract: Kids Allowance (026)

**Sender**: `AllowanceNotifier` (backend, `allowance` module) → `PushService.sendToUser(userId, message, { audience })`.

| Token `platform` | Transport | Used for |
|---|---|---|
| `fcm` (Android) / `apns` (iPhone FCM token; research F8) | `firebase-admin` FCM (existing) | Visible notifications, phone |
| `apns-watch` (raw APNs token from the watch app) | `ApnsWatchClient` (Node `http2`, ES256 provider token) | **Background** refresh pushes to the watch only (research R9) |

Visible notifications reach the watch through iOS mirroring of the iPhone notification. Visible alerts are not sent straight to the watch, which avoids duplicate banners (research R9).

**Localization**: the server renders `title` and `body` from `allowance-notification.templates.ts` in the token's `locale` (`ar` default, `en`). Amounts are formatted `25.00 SAR` / `25.00 ر.س`, with Western or Arabic-Indic digits per the existing app convention.

**Delivery timing**: always after the transaction commits.
- Purchase notifications to the parent honour `purchaseNotifications` (FR-013, FR-081).
- Request notifications ignore it (FR-053, US7-5).

---

## FCM message shape (phone)

```jsonc
{
  "token": "<fcm token>",
  "notification": { "title": "…", "body": "…" },
  "data": {                      // all values are strings (FCM requirement)
    "type": "allowance.requestCreated",
    "childId": "665f…",
    "requestId": "…",            // when relevant
    "payoutId": "…",             // when relevant
    "rev": "45"
  },
  "apns": { "payload": { "aps": {
    "category": "ALLOWANCE_REQUEST",     // only for allowance.requestCreated
    "thread-id": "allowance:<childId>",
    "sound": "default"
  } } },
  "android": { "notification": { "channelId": "allowance", "tag": "allowance:<childId>" } }
}
```

## Notification catalogue

| `data.type` | To | When (FR) | Body (en example) |
|---|---|---|---|
| `allowance.purchaseDeclined` | child | Purchase declined (FR-075, US2-10) | "Declined: 30.00 SAR at Toy Store. Over daily limit" |
| `allowance.purchase` | parent, if `purchaseNotifications` | Each purchase, approved or declined (FR-081) | "Sara spent 25.00 SAR at School canteen" / "Sara's 30.00 SAR purchase was declined: Over daily limit" |
| `allowance.requestCreated` | parent (always) | Child sent a request (FR-053) | "Sara is asking for 50.00 SAR for food" **+ actions** |
| `allowance.requestResolved` | child | Approved, partially approved or declined (FR-057) | "You got 20.00 SAR. "Use it for lunch"" / "Your request wasn't approved" |
| `allowance.requestExpired` | child | 24 h without answer (FR-052) | "Your request expired. You can ask again." |
| `allowance.payoutPaid` | child + parent | Allowance paid (FR-035), including "Pay now" | "Your 300.00 SAR allowance is here" / "Sara's 300.00 SAR allowance was paid" |
| `allowance.payoutFailed` | parent | Insufficient funds at payout (FR-031), or a system problem after the last same-morning retry (`data.reason`: `INSUFFICIENT_FUNDS` \| `SERVICE_UNAVAILABLE`) | "Couldn't pay Sara's 300.00 SAR allowance. Add money and tap Pay now." / "Sara's 300.00 SAR allowance couldn't be paid because of a problem on our side. Tap Pay now." |
| `allowance.payoutReminder` | parent | Day before, wallet below what is due (FR-033) | "Tomorrow's allowance needs 300.00 SAR. Your wallet has 200.00 SAR." |
| `allowance.topUp` | child | Parent added money (FR-075) | "+100.00 SAR from your parent" |
| `allowance.pullBack` | child | Parent took money back | "Your parent moved 50.00 SAR back" |
| `allowance.cardPaused` / `allowance.cardResumed` | child | Card status changed (US6-4) | "Your card is paused" / "Your card is active again" |
| `allowance.unlinked` | child | Unlinked (FR-006) | "Your allowance was turned off by your parent" |

Approved purchases do **not** notify the child (clarification 2026-11-18).

## Tap routing (Flutter `PushNotificationService`)

| `data.type` | Route |
|---|---|
| `allowance.requestCreated` | `/wallet/children/requests/{requestId}` (request sheet: Approve / Decline. **2 taps** total from the notification, SC-003) |
| `allowance.purchase`, `allowance.topUp` … with `childId` (parent) | `/wallet/children/{childId}` |
| `allowance.payoutFailed`, `allowance.payoutReminder` | `/wallet/children/{childId}` (shows the "Pay now" banner) |
| any `allowance.*` (child) | `/wallet` (the child allowance home, FR-076) |

Foreground messages are shown with `flutter_local_notifications` on the Android channel `allowance` / iOS `threadIdentifier = allowance:<childId>`. They also trigger a REST refresh of the affected child, because the socket event has normally already arrived.

## Actionable request notification (iOS)

Runner registers the category at launch:

```swift
UNNotificationCategory(
  identifier: "ALLOWANCE_REQUEST",
  actions: [
    UNNotificationAction(identifier: "APPROVE_FULL", title: <localized "Approve">, options: [.authenticationRequired, .foreground]),
    UNNotificationAction(identifier: "DECLINE",      title: <localized "Decline">, options: [.authenticationRequired, .foreground, .destructive]),
  ],
  intentIdentifiers: [])
```

- `.authenticationRequired` makes iOS demand Face ID or the passcode before the action runs (FR-014). `.foreground` opens the app so Flutter performs the API call.
- `NotificationActionBridge` hands `{ actionId, requestId, childId }` to Flutter (see [watch-connectivity.md](watch-connectivity.md) §3).
- Flutter calls `POST /allowance-requests/{id}/approve` with the full `amountHalalas` (from the cached request, or a `GET` first if missing), or `/decline`. On `409 REQUEST_ALREADY_RESOLVED`, it shows the current state (edge case "answered elsewhere").

Android: the notification has no action buttons. A tap on the body opens the request sheet, where Approve and Decline are one tap away (spec FR-053, clarification 2026-11-18). That is still 2 taps (SC-003).

## Watch background push (APNs, `apns-watch` tokens)

```http
POST /3/device/<token>
apns-topic: com.cirochat.zooz.chinaparts.watchkitapp
apns-push-type: background
apns-priority: 5
authorization: bearer <ES256 provider JWT, cached ≤ 50 min>

{ "aps": { "content-available": 1 }, "type": "allowance.changed", "childId": "665f…", "rev": "45" }
```

- Sent to the **child's** `apns-watch` tokens on every `allowanceUpdated`, `allowanceRequestResolved`, and each push type above that targets the child. Coalesce by sending at most one per child per 2 s window (in-memory debounce per instance).
- Watch handling: `WKApplicationDelegate.didReceiveRemoteNotification` → `store.refresh()` → `WidgetCenter.shared.reloadTimelines(ofKind: "AllowanceComplication")` only when content changed. Call the completion handler with `.newData` / `.noData`.
- APNs `410 Unregistered` / `400 BadDeviceToken` → delete that token row.
- Revoking a watch session (replace, logout, unlink) deletes the user's `apns-watch` rows, so a signed-out watch gets no more pushes. On unlink, the final refresh push is sent first.
