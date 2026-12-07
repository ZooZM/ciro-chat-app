# REST API contract: Ciro Fuel (027)

> **2026-12-07: [API.md](../API.md) replaces this file where they differ.** The app follows API.md: paged `/me` routes, no owner id in bodies, unknown fields give **400** (`forbidNonWhitelisted`, so the B-01 step fields are not sent), no cancel or car-photo upload, the category on `PATCH /car-ownerships/:id`, transaction ids are UUIDs with `amountHalalas`. The list is in [spec.md, API.md alignment](../spec.md#apimd-alignment-2026-12-07). Top-up (§9 checkout) is not in API.md and is unchanged.

**Source of truth**: `../ciro-app-backend-local/src/modules/ciro-fuel` at `2ef136e` (branch `main`), read on 2026-12-06. Every **existing** item below was copied from the controllers, DTOs, services and mappers. Items marked **[B-nn]** are backend tasks this plan adds (research Part C). Items marked **PROVISIONAL** wait for the backend team's own design.

## 0. Conventions

| Topic | Rule |
|---|---|
| Base URL | `AppConstants.apiBaseUrl`. No global prefix: routes start at `/payment-verification`, `/cars`, … |
| Success envelope | `{ "success": true, "message": "Request successful", "data": <payload> }` (`GlobalResponseInterceptor`). `FuelApi` unwraps `data`. |
| Error envelope | `{ "success": false, "error": "<Nest error name or code>", "message": "<string or string[]>", "statusCode": <int> }` (`GlobalExceptionFilter`). Today `error` is a generic name such as `"Conflict"` or `"Not Found"`; after **[B-09]** it is a stable `FUEL_*` code. |
| Auth | `Authorization: Bearer <access token>` on every call (DioClient adds it). Today only §1, §8 and `/wallet/me` check it. The rest accept anonymous calls (G-01) until **[B-03]**. |
| Ids | Mongo ObjectId hex strings. Fuel transaction and checkout ids are UUIDs. |
| Units on the wire | SAR and liters as **decimal numbers**. Checkout uses integer **halalas**. In multipart requests numbers are sent as strings; the backend converts them with `@Type(() => Number)`. |
| Dates | ISO-8601 UTC strings. |
| Validation | `ValidationPipe({ whitelist: true, transform: true })`: unknown fields are **silently dropped**. So the app can send B-01 fields before the backend accepts them, and they are simply ignored until then. |

---

## 1. Fueling session: `/payment-verification` (JWT)

All routes are class-guarded (`JwtAuthGuard`). The actor is `req.user.userId`. Every read and step is limited to **the session's driver** (`findByIdForDriver`); "driver" here means whoever started the session, owner or assigned driver.

### 1.1 `POST /payment-verification`: start

Request (JSON):

| Field | Type | Rule |
|---|---|---|
| `nfcId` | string | required, non-empty. The tag UID, or the id from the car QR code (contracts/nfc-qr.md) |
| `lat` | number | −90…90 |
| `lng` | number | −180…180 |

Server order: find the active car by `nfcId` and the station within **10 m** (in parallel) → station active → caller is owner or in `car.drivers` → `fuelType` set → `tankCapacity > 0` → expire this car's stale sessions → create (unique partial index: one open session per car).

Response `data`: `PaymentVerificationResponseDto` (§1.9), `status: "nfc-scanned"`.

| HTTP | `message` (exact) | App code |
|---|---|---|
| 400 | validation messages; `Invalid authenticated driver id` | `invalidInput` |
| 404 | `Car not found` | `tagNotLinked` |
| 409 | `No station exists within 10 meters of this location` | `notAtStation` |
| 409 | `Station is not active` | `stationInactive` |
| 403 | `Driver is not assigned to this car` | `notDriverOfCar` |
| 409 | `Car fuel type is not configured` / `Car tank capacity is not configured` | `carIncomplete` |
| 409 | `This car already has an active verification session` | `carBusy` |

**[B-10]** returns the nearest **active** station within `CIRO_FUEL_STATION_RADIUS_M` (default 75), and adds codes `FUEL_NO_STATION_NEARBY` (404) and `FUEL_STATION_INACTIVE` (409). `nfcId` is trimmed and upper-cased on lookup and on admin write.
**[B-15]** adds `ownerWalletCoversFullTank: boolean` to the response: does the owner's balance cover `tankCapacity × published price` for the car's fuel type? The balance itself is never returned.

### 1.2 `GET /payment-verification/:id`

Response: §1.9. Errors: 400 `Invalid payment verification id`; 404 `Payment verification not found`, also when the caller isn't the session's driver.

### 1.3 `POST /payment-verification/:id/dashboard-before`: step 2

`multipart/form-data`:

| Part | Rule |
|---|---|
| `file` | required; `image/jpeg`, `image/png` or `image/webp`; ≤ 20 MB; magic bytes must match the type |
| `odometerKm` **[B-01]** | optional integer string, 0–1,999,999 |
| `distanceToEmptyKm` **[B-01]** | optional integer string, 0–1,500 |
| `dashboardQrValue` **[B-01]** | optional string ≤ 256 |
| `ocrRaw` **[B-01]** | optional string ≤ 4,000 |

Stage guard: status must be `nfc-scanned`. The guard runs **before** the upload is written, so a wrong stage costs no disk. HTTP 200 → §1.9 with `status: "dashboard-before-fueling"`.

### 1.4 `POST /payment-verification/:id/pump-reading`: step 3

`multipart/form-data`:

| Part | Rule |
|---|---|
| `file` | as §1.3 |
| `fuelType` | enum `gasoline_91 \| gasoline_95 \| gasoline_98 \| diesel \| kerosene`. The app always sends the car's type (FR-041) |
| `liters` | number string, ≤ 3 decimals, ≥ 0.001 |
| `unitPrice` | number string, ≤ 2 decimals, ≥ 0.01 |
| `totalAmount` | number string, ≤ 2 decimals, ≥ 0.01 |
| `ocrRaw` **[B-01]** | optional string ≤ 4,000 |

Stage: `dashboard-before-fueling` → `pump-reading-captured`.

### 1.5 `POST /payment-verification/:id/dashboard-after`: step 4

`multipart/form-data`:

| Part | Rule |
|---|---|
| `file` | as §1.3 |
| `currentTankLevelLiters` | number string, ≤ 3 decimals, ≥ 0, **≤ car.tankCapacity** (else 400 `Current tank level cannot exceed the car tank capacity of N liters`) |
| `odometerKm`, `distanceToEmptyKm`, `ocrRaw` **[B-01]** | optional, as §1.3 |

Stage: `pump-reading-captured` → `dashboard-after-fueling`.

### 1.6 `POST /payment-verification/:id/complete`: finish

No body. It checks the evidence and decides `accepted` or `rejected`:

| Reason | Condition (server) |
|---|---|
| `car-fuel-type-mismatch` | `fuelType != car.fuelType` |
| `station-fuel-type-unsupported` | `fuelType ∉ station.fuelTypes` |
| `fuel-volume-exceeds-tank-capacity` | `liters > car.tankCapacity` |
| `unit-price-mismatch` | `round(unitPrice×1000) != round(published×1000)` |
| `total-amount-mismatch` | `round(totalAmount×100) != floor((round(liters×1000) × round(published×1000) + 5000) / 10000)` |

When accepted, a fuel transaction (`status: pending`) is created **once** (unique on `paymentVerification`), and a background job charges the **owner's** wallet. Calling `complete` again on an accepted session is safe: it returns the session and makes sure the transaction exists.

| HTTP | `message` | App |
|---|---|---|
| 409 | `Required verification evidence is missing` | `stepOutOfOrder` → reload |
| 404 | `Car not found` / `Station not found` | `notFound` |
| 503 | `Fuel prices are unavailable` / `Fuel price is not configured for this fuel type` | `pricesUnavailable` |

**[B-02]** The response (and `GET :id`) gains `fuelTransaction` (§1.9) once the transaction exists.

### 1.7 `GET /payment-verification/:id/images/:type`

`type` ∈ `dashboard-before` | **`pump`** | `dashboard-after`. Streams the file with `Content-Type` from its extension and `Cache-Control: private, no-store`. Only the session's driver can read it (**[B-16]** adds the car owner).

| HTTP | `message` |
|---|---|
| 400 | `Unknown image type` |
| 404 | `Image has not been uploaded yet` / `Image not found` / `Payment verification not found` |

> **Check first (F6)**: `GlobalResponseInterceptor` doesn't pass `StreamableFile` through, so this route probably returns JSON. Use quickstart §2.4 to check. **[B-04]**: pass `StreamableFile` (and `Buffer`) through the interceptor untouched.

### 1.8 Errors common to step routes (§1.3–§1.6)

Raised by `assertStage`, before any upload is stored:

| HTTP | `message` | App |
|---|---|---|
| 404 | `Payment verification not found` | `notFound` (clear the active session) |
| 409 | `Payment verification is already complete` | `stepOutOfOrder` → reload |
| 410 | `Payment verification session expired` | `sessionExpired` |
| 409 | `Payment verification step is out of order` | `stepOutOfOrder` → reload |
| 409 | `Payment verification changed; retry` | `stepOutOfOrder` → reload |
| 400 | `Image file is required` / `Unsupported image type: <mime>` / `File content does not match a supported image type` / multer `File too large` | `imageRejected` |

### 1.9 `PaymentVerificationResponseDto`

```jsonc
{
  "id": "…", "carId": "…", "driverId": "…", "stationId": "…",
  "status": "nfc-scanned | dashboard-before-fueling | pump-reading-captured | dashboard-after-fueling | accepted | rejected | expired",
  "carDashboardImageBefore": "/uploads/payment-verification/<uuid>.jpg",   // present once uploaded
  "carDashboardImageAfter": "…", "pumper_image": "…",
  "fuelType": "gasoline_95", "liters": 44.72, "unitPrice": 2.33, "totalAmount": 104.2,
  "authoritativeUnitPrice": 2.33, "calculatedTotalAmount": 104.2,           // after complete
  "currentTankLevelLiters": 45,
  "rejectionReasons": ["unit-price-mismatch"],
  "carFuelTypeSnapshot": "gasoline_95", "carTankCapacitySnapshot": 60,
  "carOwnerIdSnapshot": "…", "stationFuelTypesSnapshot": ["gasoline_91","gasoline_95"],
  "completedAt": "…", "createdAt": "…", "updatedAt": "…",

  // [B-01]
  "readings": {
    "before": { "odometerKm": 152340, "distanceToEmptyKm": 80, "dashboardQrValue": "ciro-fuel:car:04A2…", "dashboardQrMatchesCar": true },
    "after":  { "odometerKm": 152342, "distanceToEmptyKm": 610 }
    // ocrRaw is stored but NOT returned to the app (FR-081)
  },
  // [B-02]
  "fuelTransaction": { "id": "<uuid>", "status": "pending|processing|completed|failed|canceled", "failureReason": "insufficient_balance|transfer_error|null", "amountPaid": 104.2 },
  // [B-15], start response only
  "ownerWalletCoversFullTank": true
}
```

### 1.10 New session routes

| Route | Task | Behaviour |
|---|---|---|
| `GET /payment-verification/active` | **[B-13]** | The caller's open session (non-final, not idle past the TTL), or `data: null`. |
| `POST /payment-verification/:id/cancel` | **[B-14]** | Driver only, open statuses only → `status: canceled` (new final value). Frees the car at once. 409 if already final. |

---

## 2. Cars: `/cars` (no auth today; **[B-03]**)

### 2.1 `POST /cars`: add (FR-061)

```jsonc
{
  "brand": "Toyota", "model": "Camry",
  "licensePlate": "ABC 1234",          // server: strip spaces, upper-case, must match KSA_PLATE
  "vehicleCategory": "sedan",          // sedan|suv|crossover|pickup_truck|hatchback|coupe|minivan|commercial_van|truck
  "fuelType": "gasoline_95",
  "lifeTimeKilometers": 152000,        // number ≥ 0
  "tankCapacity": 60,                  // number (no minimum today; [B-18] ≥ 1)
  "image": "/uploads/chat/<file>.jpg", // from POST /chat/upload (§9)
  "owner": "<signed-in user id>",      // required until [B-03], then must equal the JWT user
  "isActive": true                     // optional
}
```

`KSA_PLATE = /^(?:[ABJDRSXTEGKLZNHUV]{3}\d{1,4}|[أابحدرسصطعقكلمنهوىي]{3}[0-9٠-٩]{1,4})$/`. The app's `PlateRules` mirrors it, with the extra mixed-script message.

Response: `CarResponseDto`:
```jsonc
{ "id","model","brand","licensePlate","vehicleCategory","fuelType","lifeTimeKilometers",
  "tankCapacity","image","isActive","driverIds":[],"ownerId","isGpsEnabled","gpsId","nfcId",
  "createdAt","updatedAt" }
```

| HTTP | Case |
|---|---|
| 400 | validation (`licensePlate must be a valid KSA plate (3 letters + 1-4 digits)`, …) |
| 404 | `Owner not found` |
| **500** | duplicate plate (Mongo 11000, F12). **[B-18]** → 409 `FUEL_PLATE_TAKEN` |

### 2.2 `GET /cars/owner/:ownerId` → `CarResponseDto[]` (404 `Owner not found`)

### 2.3 `PUT /cars/:id`: edit (FR-064)

Body: any subset of §2.1 (`PartialType`). The app never sends `owner`. → `CarResponseDto`. 404 `Car not found`.

### 2.4 `DELETE /cars/:id` (FR-065) → the deleted `CarResponseDto`. 404 `Car not found`.

**[B-18]**: 409 `FUEL_CAR_SESSION_ACTIVE` while the car has an open session; soft delete (`deletedAt`, `isActive: false`), so history keeps the car.

### 2.5 Routes the app does **not** call

| Route | Why |
|---|---|
| `GET /cars/:qrCode` | Looks up by `nfcId` and returns only `CarSummaryResponseDto`. It can't start a session and leaks car details (R14). **[B-04]** renames it to `GET /cars/by-tag/:nfcId` and puts it behind the admin key. |
| `GET /cars/:id` | Unreachable today (shadowed). After **[B-04]** it works, and the app may use it to refresh one car. |
| `PUT /cars/admin/:id` | Admin pairing (`nfcId`, `gpsId`). Used only in quickstart seeding. **[B-03]** puts it behind `AdminKeyGuard`. |

### 2.6 New car routes

| Route | Task | Response |
|---|---|---|
| `GET /cars/driving` (JWT) | **[B-05]** | `PopulatedCarResponseDto[]` (existing DTO: `owner: {id,name,avatarUrl,username}`, `drivers: [...]`) for cars where `drivers ∋ jwt.userId`, active and not deleted |
| `DELETE /cars/:carId/drivers/:driverId` (JWT, owner) | **[B-07]** | Updated `CarResponseDto`. Removes from `car.drivers`. Also removes from `owner-drivers` when the driver drives no other car of this owner. 404 when not a driver. |
| `ownershipCategory` on `POST`/`PUT /cars` and in `CarResponseDto` | **[B-17]** | enum `private\|family\|business` |

---

## 3. Car ownership category: `/car-ownerships` (no auth today)

Used until **[B-17]** (research R24).

| Route | Body | Response |
|---|---|---|
| `POST /car-ownerships` | `{ owner, car, category }` (category is free text today; the app sends only `private\|family\|business`) | `CarOwnershipResponseDto { id, ownerId, carId, category, createdAt, updatedAt }` |
| `GET /car-ownerships/owner/:ownerId` | — | `CarOwnershipResponseDto[]` |
| `PATCH /car-ownerships/:id` | `{ category }` | `CarOwnershipResponseDto` |
| `DELETE /car-ownerships/:id` | — | the deleted record, or `null` |

The unique index is `{ owner, car, category }`, so the same car can have several categories (G-26). The app reads the newest by `updatedAt`.

---

## 4. Owner drivers: `/owner-drivers` (no auth today)

| Route | Body | Response |
|---|---|---|
| `GET /owner-drivers/owner/:ownerId` | — | `OwnerDriversResponseDto { id, ownerId, driverIds[], createdAt, updatedAt }`. 404 `Owner drivers not found` when the owner has none. |
| `POST /owner-drivers/owner/:ownerId/drivers` | `{ driver }` | same. Invitation accept already calls this server-side; **the app doesn't call it**. |
| `DELETE /owner-drivers/owner/:ownerId/drivers/:driverId` | — | same. **Does not remove the driver from any car (G-29). The app doesn't call it**; it uses **[B-07]**. |

The app reads `GET …/owner/:ownerId` to list "my drivers" across cars on the owner home (FR-060). The per-car lists come from `car.driverIds`.

---

## 5. Driver invitations: `/driver-invitations` (no auth today)

| Route | Body / params | Response | Errors |
|---|---|---|---|
| `POST /driver-invitations` | `{ owner, driver, car }` (ObjectIds) | `DriverInvitationResponseDto { id, ownerId, driverId, carId, status: "sent", createdAt, updatedAt }` | 404 `Owner not found` / `Driver not found` / `Car not found`. A duplicate `{owner,driver,car}` hits the unique index → **500** today; **[B-08]** → 409 `FUEL_INVITE_EXISTS` |
| `PUT /driver-invitations/:id/accept` | — | `data: null` (void) | 404 `Driver invitation not found` / `Car not found`; 409 `Driver invitation already accepted\|rejected` |
| `PUT /driver-invitations/:id/reject` | — | `data: null` | same |
| `DELETE /driver-invitations/:id` | — | the deleted DTO | 404 |
| `GET /driver-invitations` | — | **every invitation in the system**. **The app never calls it** (privacy; research Part C). | |
| `GET /driver-invitations/:id` | — | one DTO | 404 |

Accepting adds the driver to `car.drivers` and to the owner's `owner-drivers`.

**[B-06]** new routes (JWT):

| Route | Response |
|---|---|
| `GET /driver-invitations/received` | `PopulatedDriverInvitationResponseDto[]` plus `owner: PopulatedUserResponseDto`, where `driver == jwt.userId` |
| `GET /driver-invitations/sent` | the same plus `driver: PopulatedUserResponseDto`, where `owner == jwt.userId` |

**[B-08]** rules:
- the owner must own the car;
- the driver isn't the owner, isn't already in `car.drivers`, and has no `sent` invitation for this car;
- after a rejection the owner can invite again (unique index only on `status: "sent"`);
- accept and reject only by the invited driver (needs **[B-03]**).

---

## 6. Stations and prices (no auth today)

### 6.1 `GET /stations` → `StationResponseDto[]`

```jsonc
{ "id","name","location":{"type":"Point","coordinates":[lng,lat]},
  "fuelTypes":["gasoline_91","gasoline_95"],"address","isActive","createdAt","updatedAt" }
```

Includes **inactive** stations, with no paging. The app filters `isActive` and sorts by distance (G-32).

### 6.2 `GET /stations/:id` → `StationResponseDto` or `data: null`

### 6.3 `GET /fuel-prices`

```jsonc
{ "id":"fuel_prices","gasoline_91":2.18,"gasoline_95":2.33,"gasoline_98":2.7,"diesel":1.66,"kerosene":1.04,
  "createdAt","updatedAt" }
```

The example values are illustrative. `updatedAt` is "last updated" (FR-084). If prices were never set, the mapper throws → **500** `An unexpected error occurred` (G-33; **[B-19]** → 404 `FUEL_PRICES_UNAVAILABLE`).

Not called by the app: `POST/PUT/DELETE /stations`, `PUT /fuel-prices` (admin; **[B-03]** puts them behind `AdminKeyGuard`).

---

## 7. Fuel transactions: `/ciro-fuel-transactions` (no auth today)

### 7.1 `GET /ciro-fuel-transactions/owner/:ownerId` → `CiroFuelTransactionResponseDto[]` (unsorted, unpaged)

```jsonc
{ "id":"<uuid>","amountPaid":104.2,"amountRefueled":44.72,"stationId","carId","driverId","ownerId",
  "paymentVerificationId","fuelType":"gasoline_95",
  "status":"pending|processing|completed|failed|canceled",
  "paymentProcessingStartedAt","paymentAttempt":1,"transferSucceededAt","transferProviderReference",
  "createdAt","updatedAt",
  "failureReason": "insufficient_balance|transfer_error"   // [B-12]
}
```

`amountPaid` is the server's `calculatedTotalAmount` (published price × liters), not the pump's total.

### 7.2 `GET /ciro-fuel-transactions/:id` → one DTO; 404 `Fuel transaction not found`

**[B-16]** adds to the detail response:
- `car: CarSummaryResponseDto`;
- `driver` and `station: PopulatedUserResponseDto` / `{id,name,address}`;
- `unitPrice`;
- `readings` (as §1.9);
- `skipped` and `pumpEnteredByOwner` flags with timestamps (G-34/G-37);
- `evidence: { dashboardBefore: bool, pump: bool, dashboardAfter: bool }`.

It also allows the car owner (`carOwnerIdSnapshot`) to read `GET /payment-verification/:id/images/:type` and `GET /payment-verification/:id`.

**[B-20]** (later): `?carId&driverId&month=YYYY-MM&status&cursor&limit` plus `GET …/owner/:ownerId/summary?month=` → `{ spentHalalas, litersMl }`.

---

## 8. Wallet and top-up (JWT)

### 8.1 `GET /wallet/me`

→ `{ accountId, balanceHalalas, currency: "SAR", frozen }`. Loaded through family_allowance's `ParentWalletCubit` (shared wallet).

### 8.2 `POST /ciro-fuel-payment/checkout`

| Header / field | Rule |
|---|---|
| `Idempotency-Key` header | **required**, UUID v4 (else 400 `{ error: "IDEMPOTENCY_KEY_REQUIRED" }`). One key per Pay intent, reused on retries. |
| `amountHalalas` | integer, 1…`ALLOWANCE_MAX_AMOUNT_HALALAS` (default 1,000,000) |
| `email` | optional; required when the user has no email on file |

Response (HTTP 200):
```jsonc
{ "paymentId":"<uuid>","orderId":"<uuid>","amountHalalas":5000,"currency":"SAR",
  "status":"initiating|pending|completed|failed","redirectUrl":"https://….edfapay.com/…",
  "providerTransactionId":null,"providerStatus":null }
```

| HTTP | `message` | App |
|---|---|---|
| 400 | `An email address is required to start an EdfaPay checkout` | `checkoutEmailRequired` → ask for an email, same key |
| 400 | `A name and phone number are required to start an EdfaPay checkout` | `checkoutProfileIncomplete` → link to the profile |
| 409 | `Idempotency key was already used with a different amount` | new key (the user changed the amount) |
| 409 | `Checkout initialization is already in progress for this idempotency key` | wait 2 s, retry the same key |
| 502 | `{ message, paymentId }`: `EdfaPay checkout outcome is unknown; check the payment status` | `checkoutUncertain` → poll §8.3 |
| 502 | `EdfaPay rejected checkout initialization` (with `paymentId`) | `checkoutUnavailable` (failed) |
| 503 | `EdfaPay checkout is not configured` | `checkoutUnavailable` |

The app opens `redirectUrl` only if it is `https` and its host is `edfapay.com` or ends with `.edfapay.com` (the backend's own check).

### 8.3 `GET /ciro-fuel-payment/:paymentId`

→ same shape as §8.2. 404 `Payment order not found` (also for another user's payment). Polled with backoff until `completed` or `failed` (research R21, R22).

### 8.4 Webhook

`POST /ciro-fuel-payment/webhook`: EdfaPay → server only, HMAC-signed. It credits the shared wallet (`TOP_UP`) on `APPROVED|SUCCESS`. **The app never decides the result from the return URL**, only from §8.3.

App configuration: `.env` `EDFAPAY_RETURN_URL_PREFIXES` (comma-separated) = the backend's `EDFAPAY_SUCCESS_URL` and `EDFAPAY_FAILURE_URL`. It is read through `AppConstants.fuelCheckoutReturnUrlPrefixes` and used only to close the webview early.

---

## 9. Car photo upload (existing chat endpoint)

`POST /chat/upload` (JWT), `multipart/form-data` with part `file` → the payload contains the uploaded file's URL (same parsing as `ChatRemoteDataSource.uploadFile`). That URL is sent as `image` on `POST`/`PUT /cars` (spec G-20). **[B-24]** (later) may add a dedicated car-photo upload with its own size and access rules.

---

## 10. PROVISIONAL: owner skip and pump entry (G-34, G-37)

Being designed by the backend team (**[B-23]**). This lists **what the app needs**, not endpoint names. The app is built against the published contract when it exists (research R28).

| Need | Notes |
|---|---|
| Driver: create a skip request for `dashboard-before` or `dashboard-after`, with the last camera frame (multipart) | One waiting request per step. No readings attached. |
| Driver: create a pump-entry request with the last frame | One waiting at a time. |
| Driver: withdraw a waiting request | Returns to the camera. |
| Session response: `pendingRequest { id, type, step, status, sentAt }`, `skipped.{before,after}At`, `pumpEnteredByOwnerAt` | Drives the waiting screen and resume (FR-056). |
| Owner: list waiting requests (with car, driver, station, step, frame URL) | Fuel home inbox (FR-033). |
| Owner: approve or decline a skip | Approve moves the session past the step with no readings. |
| Owner: send pump numbers `{ liters, unitPrice, totalAmount }` for a pump-entry request, or decline | Same validation as §1.4. The request frame becomes `pumper_image`. |
| Owner fueling own car: skip or enter directly, with no request | FR-031, FR-038. |
| Push to the owner for each request | contracts/push-notifications.md. |
| Rule: does a waiting request keep the session from expiring? | Backend decides; the app shows whatever `updatedAt` implies. |
| Frame access for the owner | Through the image route or a request-scoped one. |

---

## 11. Error catalogue: today → after [B-09]

`FuelErrorMapper` (research R23) matches **today's exact messages**, kept as constants in `lib/features/ciro_fuel/data/datasources/fuel_error_messages.dart` with a test that fails if one changes. After B-09, each exception also carries `error: <code>`, and the mapper prefers the code.

| Today (status, message) | B-09 code | App `FuelErrorCode` |
|---|---|---|
| 404 `Car not found` (start) | `FUEL_CAR_NOT_FOUND` | `tagNotLinked` |
| 409 `No station exists within 10 meters of this location` | `FUEL_NO_STATION_NEARBY` | `notAtStation` |
| 409 `Station is not active` | `FUEL_STATION_INACTIVE` | `stationInactive` |
| 403 `Driver is not assigned to this car` | `FUEL_NOT_CAR_DRIVER` | `notDriverOfCar` |
| 409 `Car fuel type is not configured` | `FUEL_CAR_INCOMPLETE` | `carIncomplete` |
| 409 `Car tank capacity is not configured` | `FUEL_CAR_INCOMPLETE` | `carIncomplete` |
| 409 `This car already has an active verification session` | `FUEL_CAR_SESSION_ACTIVE` | `carBusy` |
| 410 `Payment verification session expired` | `FUEL_SESSION_EXPIRED` | `sessionExpired` |
| 409 `Payment verification step is out of order` | `FUEL_STEP_OUT_OF_ORDER` | `stepOutOfOrder` |
| 409 `Payment verification is already complete` | `FUEL_SESSION_COMPLETE` | `stepOutOfOrder` |
| 409 `Payment verification changed; retry` | `FUEL_SESSION_CHANGED` | `stepOutOfOrder` |
| 409 `Required verification evidence is missing` | `FUEL_EVIDENCE_MISSING` | `stepOutOfOrder` |
| 400 image messages (§1.8) | `FUEL_IMAGE_INVALID` | `imageRejected` |
| 400 `Current tank level cannot exceed…` | `FUEL_TANK_LEVEL_TOO_HIGH` | `tankLevelTooHigh` |
| 503 `Fuel prices are unavailable` / `…not configured for this fuel type` | `FUEL_PRICES_UNAVAILABLE` | `pricesUnavailable` |
| 500 on `POST /cars` with a duplicate plate | `FUEL_PLATE_TAKEN` (409, B-18) | `plateTaken` |
| 500 on a duplicate invitation | `FUEL_INVITE_EXISTS` (409, B-08) | `inviteExists` |
| 404 `Payment verification not found` / `Fuel transaction not found` / `Payment order not found` | `FUEL_NOT_FOUND` | `notFound` |
