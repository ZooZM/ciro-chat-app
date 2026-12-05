# REST API Contract: Kids Allowance (026)

**Backend**: `../chat-app-backend` (NestJS 11) | **Base URL**: `AppConstants.apiBaseUrl` (no `/api` prefix, matching `auth`, `chat`, `users`)

## Conventions

- **Auth**: every route has `@UseGuards(JwtAuthGuard)` and `Authorization: Bearer <accessToken>`. The acting user is **always** `req.user.userId`. A `childId` in the path only addresses a resource. The service re-checks that the actor is that child's active parent, and answers `404 CHILD_NOT_FOUND` otherwise, so callers cannot probe which children exist. Exceptions are marked **[DEV]** and **[ADMIN]**.
- **Success envelope** (`GlobalResponseInterceptor`): `{ "success": true, "message": "Request successful", "data": <payload> }`. The payloads below show `data` only.
- **Error envelope** (`GlobalExceptionFilter`): `{ "success": false, "error": "<CODE>", "message": "<human text>", "statusCode": 409 }`. Clients switch on `error`. Validation failures keep Nest's `400` with `error: "Bad Request"` and `message: string[]`.
- **Money**: integer halalas in `…Halalas` fields, plus `"currency": "SAR"` on each money object. Amount inputs are `@IsInt() @Min(1)` and capped by `ALLOWANCE_MAX_AMOUNT_HALALAS` (requests: `ALLOWANCE_MAX_REQUEST_HALALAS`).
- **Idempotency**: `POST` routes that move money and have no natural key need the header `Idempotency-Key: <uuid v4>`. A retry with the same key returns the original result (the ledger `idempotencyKey` is unique).
- **Pagination**: `?cursor=<opaque>&limit=<1..100, default 30>` → `{ items: [...], nextCursor: string | null }`, newest first.
- **Ledger down**: any money route answers `503 LEDGER_UNAVAILABLE` when MongoDB is not a replica set (research R2).

---

## Shared objects

```jsonc
// Money fields always come as integers. Example: 25.00 SAR → 2500.

// ChildListItem
{
  "childId": "665f…", "name": "Sara", "phoneNumber": "+9665…", "avatarUrl": "",
  "rev": 42,
  "balanceHalalas": 17500, "spentTodayHalalas": 2500, "currency": "SAR",
  "cardStatus": "active",                 // active | paused | inactive
  "hasPendingRequest": true
}

// ChildSummary  (FR-070, FR-080; definitions in data-model.md §3)
{
  "childId": "665f…", "childName": "Sara", "rev": 42, "currency": "SAR",
  "balanceHalalas": 17500,
  "spentTodayHalalas": 2500,
  "effectiveDailyLimitHalalas": 5000,     // daily limit + today's approved requests
  "availableTodayHalalas": 2500,
  "spentThisMonthHalalas": 12500,         // current allowance month, net of refunds
  "allowancePaidThisMonthHalalas": 30000,
  "leftThisMonthHalalas": 17500,
  "allowanceWindow": { "from": "2026-11-15", "to": "2026-12-14" },
  "cardStatus": "active",
  "pendingRequest": null,                 // AllowanceRequest | null
  "lastResolvedRequest": null,            // most recent non-pending request in last 24h, for status chips
  "failedPayout": null,                   // { payoutId, month, amountHalalas, failureReason, payableUntil } | null  ("Pay now")
  "limits": { "dailyLimitHalalas": 5000, "perPurchaseMaxHalalas": 3000, "maxRequestHalalas": 50000 },
  "nextDay": { "startsAt": "2026-11-18T21:00:00.000Z", "availableTodayHalalas": 5000 },
                                          // startsAt = next 00:00 Asia/Riyadh; clients show it in device-local time (edge case "child in another time zone")
  "updatedAt": "2026-11-18T15:04:05.000Z"
}

// AllowanceSettings  (FR-010..013)
{
  "childId": "665f…",
  "monthlyAmountHalalas": 30000, "payoutDay": 15,
  "dailyLimitHalalas": 5000, "perPurchaseMaxHalalas": 3000,
  "blockedCategories": ["gaming"],
  "alwaysBlockedCategories": ["gambling", "alcohol_tobacco", "adult"],   // read-only
  "purchaseNotifications": true,
  "nextPayoutDate": "2026-12-15", "currency": "SAR", "updatedAt": "…"
}

// ActivityItem  (one row of the child's transaction list, FR-043/070/080)
{
  "id": "…", "occurredAt": "2026-11-18T09:12:00.000Z",
  "kind": "purchase",       // purchase | purchase_declined | refund | purchase_reversal |
                            // allowance_payout | payout_failed | top_up | pull_back |
                            // request_approved | request_declined | request_expired |
                            // request_cancelled | unlink_return
  "direction": "out",       // in | out | none   (child's perspective; none = no money moved)
  "amountHalalas": 2500, "currency": "SAR",
  "merchantName": "School canteen", "category": "food_dining",
  "declineReason": null,    // CARD_INACTIVE | CARD_PAUSED | BLOCKED_CATEGORY | OVER_PER_PURCHASE_LIMIT |
                            // OVER_DAILY_LIMIT | INSUFFICIENT_BALANCE | SERVICE_UNAVAILABLE
  "requestId": null, "payoutId": null, "note": null,
  "initiator": "child"      // parent | child | system | simulation
}

// AllowanceRequest  (FR-050..057)
{
  "id": "…", "childId": "…", "childName": "Sara",
  "amountHalalas": 5000, "currency": "SAR",
  "reason": "food",          // food | transport | school | other
  "source": "watch",         // phone | watch
  "status": "pending",       // pending | approved | partially_approved | declined | expired | cancelled
  "approvedAmountHalalas": null, "parentNote": null,
  "createdAt": "…", "expiresAt": "…", "resolvedAt": null,
  "exceedsPerPurchaseMax": true   // parent-side warning (edge case: request > per-purchase max)
}
```

---

## Wallet (module `wallet`)

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `GET /wallet/me` | any | — | `{ "accountId", "balanceHalalas", "currency": "SAR", "frozen": false }` (creates the wallet on first call; FR-026) | `503 LEDGER_UNAVAILABLE` |

## Family (module `family`)

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `GET /family/me` | any | — | `{ "role": "none" \| "parent" \| "child", "parent": { "id", "name", "avatarUrl" } \| null, "children": ChildListItem[] }` | — |
| `POST /family/link-codes` | parent-to-be | — | `{ "code", "qrPayload": "cirochat://family/link?c=<code>", "expiresAt" }`. Replaces this parent's previous unused code. | `409 ACCOUNT_IS_CHILD`, `409 MAX_CHILDREN_REACHED` |
| `GET /family/link-codes/current` | parent | — | `{ "state": "issued" \| "claimed", "expiresAt", "child": { "id", "name", "phoneNumber" } \| null }` | `404 LINK_CODE_INVALID_OR_EXPIRED` |
| `DELETE /family/link-codes/current` | parent | — | `204` | — |
| `POST /family/link-codes/preview` | child-to-be | `{ "code" }` | `{ "parent": { "name", "avatarUrl" }, "expiresAt" }` (no side effects; FR-002) | `404 LINK_CODE_INVALID_OR_EXPIRED`, `409 LINK_CODE_ALREADY_USED`, `409 CANNOT_LINK_SELF`, `409 CHILD_ALREADY_LINKED`, `409 ACCOUNT_IS_PARENT` |
| `POST /family/link-codes/claim` | child-to-be | `{ "code" }` | `{ "state": "claimed", "parent": { "name" } }`. The parent gets the socket event `familyLinkClaimed`. | same as preview; `429` (ThrottlerGuard 10/min) |
| `POST /family/link-codes/current/confirm` | parent | — | `{ "child": ChildListItem }`. Creates the link, child account, default settings and card (FR-003). The child gets `allowanceUpdated{reason:"linked"}`. | `409 LINK_CODE_NOT_CLAIMED`, `404 LINK_CODE_INVALID_OR_EXPIRED`, `409 CHILD_ALREADY_LINKED`, `409 ACCOUNT_IS_PARENT`, `409 MAX_CHILDREN_REACHED` |
| `DELETE /family/children/{childId}` | parent | — | `{ "returnedHalalas", "currency": "SAR" }`. One transaction: balance → parent, pending request cancelled, card inactive, watch session revoked (FR-006). | `404 CHILD_NOT_FOUND` |

## Allowance (module `allowance`)

Parent routes take `{childId}`. Child routes use `me`. A child calling a parent route gets `404`. There is no child route that writes settings (FR-007, US1-5).

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `GET /allowance/children/{childId}/summary` | parent | — | `ChildSummary` | `404 CHILD_NOT_FOUND` |
| `GET /allowance/me/summary` | child | — | `ChildSummary` | `404 NOT_A_LINKED_CHILD` |
| `GET /allowance/children/{childId}/settings` | parent | — | `AllowanceSettings` | `404` |
| `GET /allowance/me/settings` | child | — | `AllowanceSettings` (read-only; FR-071) | `404` |
| `PUT /allowance/children/{childId}/settings` | parent | `{ monthlyAmountHalalas, payoutDay, dailyLimitHalalas, perPurchaseMaxHalalas, blockedCategories, purchaseNotifications }` (all required) | `AllowanceSettings`. Both get `allowanceUpdated{reason:"settings"}`. | `400 PER_PURCHASE_ABOVE_DAILY_LIMIT` (US1-6), `400` validation |
| `GET /allowance/children/{childId}/transactions` | parent | `?cursor&limit` | `{ items: ActivityItem[], nextCursor }` | `404` |
| `GET /allowance/me/transactions` | child | `?cursor&limit` | `{ items: ActivityItem[], nextCursor }` | `404` |
| `POST /allowance/children/{childId}/top-ups` | parent | header `Idempotency-Key`; `{ amountHalalas }` | `{ entryId, parentBalanceHalalas, summary: ChildSummary }` | `409 INSUFFICIENT_FUNDS`, `400 IDEMPOTENCY_KEY_REQUIRED` |
| `POST /allowance/children/{childId}/pull-backs` | parent | header `Idempotency-Key`; `{ amountHalalas }` | `{ entryId, parentBalanceHalalas, summary }` | `409 AMOUNT_EXCEEDS_CHILD_BALANCE` (US6-3) |
| `POST /allowance/children/{childId}/payouts/{payoutId}/pay` | parent | — | `{ payout: { id, month, status: "paid_late", amountHalalas }, summary }` (FR-032 "Pay now") | `409 INSUFFICIENT_FUNDS`, `409 PAYOUT_NOT_PAYABLE` (already paid / past next payout date) |

## Cards (module `cards`)

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `GET /cards/children/{childId}` | parent | — | `{ "cardId", "last4", "status", "provider": "stub" }` | `404` |
| `GET /cards/me` | child | — | same | `404` |
| `POST /cards/children/{childId}/pause` | parent | — | `{ "status": "paused" }`. Takes effect on the next authorization (FR-059). | `409 CARD_INACTIVE` |
| `POST /cards/children/{childId}/resume` | parent | — | `{ "status": "active" }` | `409 CARD_INACTIVE` |

## Allowance requests (module `allowance-requests`)

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `POST /allowance-requests` | child | `{ "amountHalalas", "reason", "source": "phone" \| "watch" }` | `AllowanceRequest`. The parent gets `allowanceRequestCreated` + push (FR-053). | `409 REQUEST_ALREADY_PENDING` (body includes `data.pending: AllowanceRequest`; US5-2), `404 NOT_A_LINKED_CHILD`, `429` |
| `GET /allowance-requests/me` | child | `?cursor&limit` | `{ items: AllowanceRequest[], nextCursor }` | — |
| `POST /allowance-requests/{id}/cancel` | child (owner) | — | `AllowanceRequest` (`cancelled`) | `409 REQUEST_ALREADY_RESOLVED`, `404` |
| `GET /allowance-requests` | parent | `?status=pending\|resolved&cursor&limit` | `{ items: AllowanceRequest[], nextCursor }` (all of this parent's children) | — |
| `POST /allowance-requests/{id}/approve` | parent (owner) | `{ "amountHalalas", "note"?: string ≤ 140 }`. Full amount = request amount; partial is `0 < x < amount`. | `{ request: AllowanceRequest, summary: ChildSummary }`. One transaction: ledger move + today's boost (FR-055). | `409 INSUFFICIENT_FUNDS` (request stays pending; US5-7), `409 REQUEST_ALREADY_RESOLVED` (body includes current request; FR-056), `400 APPROVED_AMOUNT_INVALID` |
| `POST /allowance-requests/{id}/decline` | parent (owner) | `{ "note"?: string ≤ 140 }` | `{ request: AllowanceRequest }` | `409 REQUEST_ALREADY_RESOLVED` |

## Auth additions (module `auth`)

| Method & path | Actor | Request | `data` | Errors |
|---|---|---|---|---|
| `POST /auth/device-sessions` | linked child (phone) | `{ "deviceType": "watch" }` | `{ "sessionId", "accessToken", "refreshToken" }`. Revokes any previous watch session (R8). | `403 WATCH_REQUIRES_LINKED_CHILD` |
| `DELETE /auth/device-sessions/watch` | any | — | `204` (idempotent) | — |
| `POST /auth/refresh` *(existing, extended)* | — | `{ "refreshToken" }` | `{ accessToken, refreshToken, user }`. Tokens with `sid` rotate within their session. | `401 "Refresh token revoked"`, `401 "Invalid or expired refresh token"` (unchanged strings) |
| `POST /auth/device-token` *(existing, now with DTO)* | any | `{ "token", "platform": "fcm" \| "apns" \| "apns-watch", "locale"?: "ar" \| "en" }` | `204` | `400` |

Every newly minted refresh token carries `typ: "refresh"`, and `JwtStrategy` rejects such a token used as a bearer access token with `401` (research F5).

## [DEV] Simulation (module `cards-dev` + `wallet-dev`; FR-060–062)

Registered **only when `NODE_ENV !== 'production'`**. Guards: `JwtAuthGuard` + `NonProductionGuard` + `AdminKeyGuard` (header `x-admin-key: <ADMIN_API_KEY>`; an unset key locks the route).

Target card: if the acting user is a linked child, it is their own card. If the acting user is a parent, `childId` is required and must be their child (`404` otherwise).

| Method & path | Request | `data` |
|---|---|---|
| `POST /dev/cards/simulate/purchase` | `{ "childId"?, "merchantName", "category", "amountHalalas" }` | `{ "transactionId", "outcome": "approved" \| "declined", "declineReason": null \| DeclineReason, "summary": ChildSummary }`. It goes through `CardEventsService.handle()` exactly like an issuer `authorization_request`. |
| `POST /dev/cards/simulate/refund` | `{ "childId"?, "originalTransactionId", "amountHalalas" }` | `{ "transactionId", "creditedTo": "child" \| "former_parent", "summary" }`. `409 REFUND_EXCEEDS_REMAINING` |
| `POST /dev/wallet/simulate/top-up` | header `Idempotency-Key`; `{ "amountHalalas" }` | `{ "entryId", "balanceHalalas" }` (credits the acting user's wallet from `system:simulation_funding`; FR-061) |
| `POST /dev/allowance/jobs/{job}/run` | `job ∈ payouts \| reminders \| request-expiry`; `{ "asOf"?: ISO-8601 }` | `{ "processed": n }`. Runs the scheduled job right away as if the time were `asOf` (default now), so QA does not wait for 06:00 Riyadh. Only touches the acting user's own family (parent or child). |
| `POST /dev/wallet/reconciliation/run` | — | `{ \"reportId\", \"status\": \"ok\" \| \"mismatch\" }`. Runs the ledger reconciliation (R15) right away, across all accounts. |

"Simultaneous purchases" (FR-062) means the client fires N independent `purchase` requests at once (`Future.wait` / `Promise.all`). There is no batch endpoint, so the server sees real concurrency.

## [ADMIN] Operations

| Method & path | Guard | `data` |
|---|---|---|
| `GET /admin/ledger/reconciliation?limit=10` | `AdminKeyGuard` only | `{ items: ReconciliationReport[] }` (FR-022; every mismatch also raises an ops alert) |

---

## Error code catalogue

| `error` | HTTP | Meaning |
|---|---|---|
| `LEDGER_UNAVAILABLE` | 503 | MongoDB not a replica set / ledger disabled |
| `CHILD_NOT_FOUND` | 404 | Not your child (or no such child) |
| `NOT_A_LINKED_CHILD` | 404 | Child-only route called by a non-child |
| `LINK_CODE_INVALID_OR_EXPIRED` | 404 | Unknown or expired code (US1-3) |
| `LINK_CODE_ALREADY_USED` | 409 | Code already claimed by someone (US1-3) |
| `LINK_CODE_NOT_CLAIMED` | 409 | Parent confirmed before a child claimed |
| `CANNOT_LINK_SELF` | 409 | Parent scanned own code |
| `CHILD_ALREADY_LINKED` | 409 | Scanner is already somebody's child |
| `ACCOUNT_IS_PARENT` | 409 | Scanner has linked children |
| `ACCOUNT_IS_CHILD` | 409 | A linked child tried to add children |
| `MAX_CHILDREN_REACHED` | 409 | 10 children already (FR-005) |
| `PER_PURCHASE_ABOVE_DAILY_LIMIT` | 400 | US1-6 |
| `INSUFFICIENT_FUNDS` | 409 | Parent wallet too low (top-up, approve, pay now) |
| `AMOUNT_EXCEEDS_CHILD_BALANCE` | 409 | Pull-back > balance (US6-3) |
| `PAYOUT_NOT_PAYABLE` | 409 | Already paid, or past the next payout date |
| `CARD_INACTIVE` | 409 | Card of an unlinked child |
| `REQUEST_ALREADY_PENDING` | 409 | One pending request at a time (FR-051) |
| `REQUEST_ALREADY_RESOLVED` | 409 | Second answer, or answer after expiry/cancel (FR-056) |
| `APPROVED_AMOUNT_INVALID` | 400 | Partial amount not in `(0, requested)` |
| `REFUND_EXCEEDS_REMAINING` | 409 | Refund > amount left to refund (edge case) |
| `IDEMPOTENCY_KEY_REQUIRED` | 400 | Missing `Idempotency-Key` |
| `WATCH_REQUIRES_LINKED_CHILD` | 403 | Watch session for a non-child |
