# Push notifications contract: Ciro Fuel (027)

The backend has no fuel notifications today (spec G-14). This contract is what backend task **[B-11]** sends and what the app does with it. Skip and pump-entry request pushes (FR-033) follow the same shape. Their final payload comes from the backend's G-34/G-37 design ([B-23]).

Transport is the existing FCM path (`PushService.sendToUser` from 026, with the user's `locale` for the text). `data` values are strings.

## 1. Types

| `data.type` | Sent to | When | `data` fields | Title / body (EN; AR from locale) |
|---|---|---|---|---|
| `fuel.payment_completed` | car owner | A **driver's** fuel transaction reaches `completed` (FR-058) | `transactionId`, `verificationId`, `carId`, `driverId`, `litersMl`, `amountHalalas` | "Fuel paid" / "{driver} fueled {brand model} · {liters} L · SAR {amount}" |
| `fuel.payment_failed` | car owner (also for their own fueling when `failureReason = insufficient_balance`) | A transaction reaches `failed` (FR-055) | `transactionId`, `verificationId`, `carId`, `driverId`, `failureReason` | insufficient balance: "Top up your Ciro wallet" / "A fueling of {brand model} couldn't be paid" |
| `fuel.session_rejected` | car owner | A **driver's** session completes as `rejected` (FR-058) | `verificationId`, `carId`, `driverId`, `stationId`, `reasons` (comma-separated rejection values) | "Fueling rejected" / "{driver} · {brand model}: {first reason}" |
| `fuel.skip_requested` (PROVISIONAL) | car owner | Driver asks to skip a dashboard step | `requestId`, `verificationId`, `carId`, `driverId`, `step` | "Skip request" / … |
| `fuel.pump_entry_requested` (PROVISIONAL) | car owner | Driver asks the owner to enter the pump numbers | `requestId`, `verificationId`, `carId`, `driverId` | "Pump numbers needed" / … |

Rules:
- Owners are **never** notified about their own fuelings, except `payment_failed` for an insufficient balance, because they need to top up either way.
- **Drivers get no fuel pushes** in this feature (spec Out of Scope). They see the outcome on the result screen.
- Text never includes the owner's balance.

## 2. App handling (`PushNotificationService`)

- `static bool isFuelType(String? type) => type?.startsWith('fuel.') ?? false;`, next to `isAllowanceType`.
- **Foreground**: show a local notification on the existing channel. The payload is the JSON of `data`.
- **Tap routing** (`appRouter.push`):

| Type | Route |
|---|---|
| `fuel.payment_completed`, `fuel.payment_failed` | `/wallet/fuel/transactions/:transactionId` (FR-058) |
| `fuel.session_rejected` | `/wallet/fuel/rejections/:verificationId`. This shows car, driver, station, time and every reason; it needs B-16 owner read access to the session. |
| `fuel.skip_requested`, `fuel.pump_entry_requested` | `/wallet/fuel/requests/:requestId` (built in Phase 7) |

- **On receipt**, trigger `FuelHomeCubit.refresh()` when it is alive (through a small `FuelEventBus` in `data/realtime/`, the same pattern as `AllowanceEventBus`). Never write to the cache from the push payload: the refresh reads the server.
- **Teardown**: nothing new. `dispose()` already cancels the subscriptions and unregisters the token (V-B).
- **Background isolate**: no work (constitution §6).
