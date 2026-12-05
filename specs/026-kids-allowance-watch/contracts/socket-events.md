# Socket.IO Event Contract: Kids Allowance (026)

**Emitter**: `ChatGateway.emitToUser(userId, event, payload)` (new public method) → `this.server.to(\`user:${userId}\`).emit(event, payload)`. The `user:{userId}` room is joined in `handleConnection`, and the Redis adapter fans out across instances.

**Rule**: emit **after** the Mongo transaction commits, never inside it. A failed emit is logged and ignored, because clients recover on their next REST fetch (app resume or screen open).

**Flutter receiver**: `SocketService` registers each handler in `_setupListeners()` using the IV-A pattern and exposes **listener lists**, because several Cubits listen at once:

```dart
_socket?.on(SocketEvents.allowanceUpdated, (data) {
  if (data == null || data is! Map) return;
  final map = Map<String, dynamic>.from(data);
  for (final l in List.of(_allowanceUpdatedListeners)) { l(map); }
});
// addAllowanceUpdatedListener / removeAllowanceUpdatedListener, same for the others
```

Nested maps inside the payload (`summary`, `transaction`, `request`) are also `Map<dynamic, dynamic>`. The data-layer models parse them with `Map<String, dynamic>.from(x as Map)` after an `is Map` check, never with `as Map<String, dynamic>`.

**Idempotency**: every payload carries the child's monotonic `rev`. `AllowanceLocalDataSource` drops a payload whose `rev` is **lower** than the stored `rev` for that child. An equal `rev` is accepted: a REST refresh after Riyadh midnight changes today's figures without a rev bump. Duplicate and out-of-order events are therefore harmless (constitution IV).

---

## `allowanceUpdated` (server → client)

**Recipients**: the child, and the active parent (the former parent too for `unlinked`).

```jsonc
{
  "childId": "665f…",
  "rev": 43,
  "reason": "purchase",
  // purchase | purchase_declined | refund | purchase_reversal | payout | payout_failed |
  // top_up | pull_back | request_approved | settings | card_paused | card_resumed |
  // linked | unlinked
  "summary": { /* ChildSummary, see rest-api.md; null when reason = "unlinked" */ },
  "transaction": { /* ActivityItem, present when a row was added to the activity list */ }
}
```

What clients do:
- **Phone (parent or child)**: upsert `summary` and `transaction` into SQLite.
  - `linked`: refetch `GET /family/me`.
  - `unlinked`: the child clears `child_self` and the role becomes `none` (US8-2); the parent removes the child row.
- **Phone (child) with the watch app installed and reachable**: `WatchSessionService.sendRefreshHint(rev)` (optional hint; research R9).

## `allowanceRequestCreated` (server → parent)

```jsonc
{ "childId": "665f…", "rev": 44, "request": { /* AllowanceRequest */ } }
```

Parent phone: upsert into `allowance_requests`; the inbox badge updates.

## `allowanceRequestResolved` (server → child and parent)

Sent for every transition out of `pending`: `approved`, `partially_approved`, `declined`, `expired`, `cancelled`.

```jsonc
{ "childId": "665f…", "rev": 45, "request": { /* AllowanceRequest with final status, approvedAmountHalalas, parentNote */ } }
```

For approvals, an `allowanceUpdated{reason:"request_approved"}` with the new summary is emitted right after.

## `familyLinkClaimed` (server → parent)

```jsonc
{ "child": { "id": "…", "name": "Sara", "phoneNumber": "+9665…" }, "expiresAt": "…" }
```

The parent's "Add child" QR screen switches to the confirm step (FR-003). If the parent's socket is down, the screen falls back to `GET /family/link-codes/current` when it resumes.

---

## `SocketEvents` constants to add (Flutter `lib/core/network/socket_events.dart`)

```dart
static const String allowanceUpdated = 'allowanceUpdated';
static const String allowanceRequestCreated = 'allowanceRequestCreated';
static const String allowanceRequestResolved = 'allowanceRequestResolved';
static const String familyLinkClaimed = 'familyLinkClaimed';
```

These are server → client only. The client emits nothing new.
