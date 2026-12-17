# Ciro Fuel API

HTTP reference for every route in `src/modules/ciro-fuel/` (74 routes; `DELETE /cars/:id/tag` added by B-26 and `GET /cars/driving` listed on 2026-12-16). It matches the controllers and DTOs as of branch `refactor/code-improvements`. The Postman collection `ciro-app-backend-local.postman_collection.json` has a request for each route.

## Contents

1. [Conventions](#1-conventions)
2. [Enums and shared types](#2-enums-and-shared-types)
3. [Fuel prices](#3-fuel-prices)
4. [Stations](#4-stations)
5. [Cars](#5-cars)
6. [Car ownerships and transfer requests](#6-car-ownerships-and-transfer-requests)
7. [Driver invitations](#7-driver-invitations)
8. [Owner drivers](#8-owner-drivers)
9. [Payment verification](#9-payment-verification)
10. [Ciro Fuel transactions](#10-ciro-fuel-transactions)
11. [End-to-end flows](#11-end-to-end-flows)

---

## 1. Conventions

### Authentication

| Label | Meaning |
| --- | --- |
| **JWT** | `Authorization: Bearer <accessToken>`. Every route needs it. |
| **Admin** | JWT **and** header `x-admin-key: <ADMIN_API_KEY>`. A wrong or missing key returns 401/403. |

The user id comes from the token (`req.user.userId`). Routes never accept the caller's id in the body.

### Response envelope

Every success is wrapped by the global interceptor:

```json
{ "success": true, "message": "...", "data": { } }
```

Every error:

```json
{ "success": false, "error": "Conflict", "message": "Car not found", "statusCode": 409, "data": { } }
```

`data` appears on an error only when the service adds details (for example `{ "driverIds": [...] }`). Non-HTTP errors become a generic 500. The response shapes below describe the content of `data` on success.

### Validation

- The global `ValidationPipe` uses `whitelist` and `forbidNonWhitelisted`. **A body field that is not in the DTO returns 400.** Do not send `image` or `owner` when creating your own car, for example.
- Every `:id` path param marked *ObjectId* must be 24 hex characters, else `400 "<param> must be a valid ObjectId"`.
- Transaction ids are UUIDs (`ParseUUIDPipe`), not ObjectIds.
- Multipart number fields (`liters`, `unitPrice`, ...) are sent as text and converted by the server.

### Pagination

List routes marked **paged** take:

| Query | Type | Rule |
| --- | --- | --- |
| `cursor` | string | Opaque. Use the `nextCursor` of the previous page. Invalid value returns `400 "Invalid cursor"`. |
| `limit` | integer | 1 to 100, default 30. |

Newest first (`createdAt` descending, `_id` as tiebreak). Response:

```json
{ "items": [ ... ], "nextCursor": "MTcwMD..." }
```

`nextCursor` is `null` on the last page. Driver-invitation lists also accept `status` (see 2.3).

### Money

Amounts are in **SAR** (decimal) in verification fields and in `amountPaid`, and in **halalas** (integer, 1 SAR = 100) in `amountHalalas`. Prices per liter have at most 3 decimals. Totals have at most 2.

### Caching

`GET /fuel-prices` and the station reads are cached in Redis. Every write invalidates the cache, so clients never see stale data after an update. Payment decisions read the database directly.

### Common errors

| Status | When |
| --- | --- |
| 400 | Validation failed, bad id, bad cursor. |
| 401 | Missing or invalid JWT. |
| 403 | Wrong role (not the main owner, wrong admin key). |
| 404 | Missing resource. For resources of other users the API also returns 404, so ids cannot be probed. |
| 409 | State conflict (duplicate, wrong step, stale request). |
| 410 | Expired (transfer request, invitation, verification session, manual review). |
| 429 | Rate limit (100 requests per minute by default). |

---

## 2. Enums and shared types

### 2.1 Fuel and vehicle

| Enum | Values |
| --- | --- |
| `FuelTypes` | `gasoline_91`, `gasoline_95`, `gasoline_98`, `diesel`, `kerosene` |
| `VehicleCategory` | `sedan`, `suv`, `crossover`, `pickup_truck`, `hatchback`, `coupe`, `minivan`, `commercial_van`, `truck` |

### 2.2 Statuses

| Enum | Values |
| --- | --- |
| `CarTransferStatus` | `pending`, `accepted`, `rejected`, `cancelled`, `expired` |
| `DriverInvitationStatus` | `sent`, `accepted`, `rejected`, `expired` |
| `TransactionStatus` | `pending`, `processing`, `completed`, `failed`, `canceled` |
| `PaymentVerificationStatus` | `nfc-scanned`, `dashboard-before-fueling`, `pump-reading-captured`, `dashboard-after-fueling`, `manual-review-pending`, `accepted`, `rejected`, `expired` |
| `PaymentFailureReason` (admin only) | `INSUFFICIENT_BALANCE`, `WALLET_FROZEN`, `LEDGER_REJECTED`, `INVALID_AMOUNT`, `MAX_ATTEMPTS` |
| `PaymentVerificationRejectionReason` | `car-fuel-type-mismatch`, `station-fuel-type-unsupported`, `fuel-volume-exceeds-tank-capacity`, `fuel-volume-exceeds-tank-space`, `unit-price-mismatch`, `total-amount-mismatch`, `manual-review-rejected` |

### 2.3 Query filters

`status` on driver-invitation lists is one of `DriverInvitationStatus`.

### 2.4 Validation constants

| Constant | Value |
| --- | --- |
| Car `model`, `brand` max length | 100 |
| Car `tankCapacity` | greater than 0, at most 500 L |
| Car `lifeTimeKilometers` | 0 to 10,000,000 |
| Device id (`nfcId`, `gpsId`, QR code) | max 64 chars, pattern `^[A-Za-z0-9:_-]+$` |
| License plate | 3 letters + 1 to 4 digits (`ABC1234`) from letters `ABJDRSXTEGKLZNHUV`, or 3 Arabic letters + digits. Spaces are removed and Latin letters are upper-cased before matching. |
| Station `name` / `address` max length | 200 / 500 |
| Ownership `category` | free text, trimmed, 1 to 50 chars, default `private` |
| Driver invitation batch | 1 to 100 drivers |
| Owner-driver list (admin create) | at most 100 drivers |
| Evidence image | JPEG, PNG or WebP, max 8 MiB, content checked against the file signature |
| Manual review `reason` / `note` | max 500 chars |

---

## 3. Fuel prices

Base path: `/fuel-prices`

### GET `/fuel-prices` · JWT

Current official price per liter (SAR).

**200**
```json
{
  "id": "665f...",
  "gasoline_91": 2.18, "gasoline_95": 2.33, "gasoline_98": 2.47,
  "diesel": 1.15, "kerosene": 0.93,
  "createdAt": "2026-12-06T10:00:00.000Z", "updatedAt": "2026-12-06T10:00:00.000Z"
}
```

### PUT `/fuel-prices` · Admin

Replaces all five prices. All five fields are required. Each must be a positive number, at most 3 decimals, at most 100.

```json
{ "gasoline_91": 2.18, "gasoline_95": 2.33, "gasoline_98": 2.47, "diesel": 1.15, "kerosene": 0.93 }
```

**200** same shape as GET. **400** on a missing or invalid price.

---

## 4. Stations

Base path: `/stations`. A station is a fuel pump location. It is never deleted: `DELETE` deactivates it, because verifications keep referencing it.

**StationResponse**
```json
{
  "id": "665f...", "name": "Station A",
  "location": { "type": "Point", "coordinates": [46.6753, 24.7136] },
  "fuelTypes": ["gasoline_91", "diesel"],
  "address": "King Fahd Rd", "isActive": true,
  "createdAt": "...", "updatedAt": "..."
}
```

`coordinates` is `[lng, lat]`.

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| POST | `/stations` | Admin | Create a station |
| GET | `/stations` | JWT | Active stations, **paged** |
| GET | `/stations/admin` | Admin | All stations, inactive included, **paged** |
| GET | `/stations/:id` | JWT | One station (*ObjectId*) |
| PUT | `/stations/:id` | Admin | Partial update |
| DELETE | `/stations/:id` | Admin | Deactivate (`isActive: false`) |

### POST `/stations`

```json
{
  "name": "Station A",
  "lat": 24.7136,
  "lng": 46.6753,
  "fuelTypes": ["gasoline_91", "diesel"],
  "address": "King Fahd Rd"
}
```

`lat` -90..90, `lng` -180..180, `fuelTypes` at least one, no duplicates.

**201** StationResponse. **409** `A station with this name and address already exists`, or `A station already exists within 10 meters of this location`.

### PUT `/stations/:id`

Every field is optional; only the given ones change: `name`, `address`, `fuelTypes`, `isActive`, `lat`, `lng`. `lat` and `lng` must be sent **together** (moving needs both). A move that ends within 10 m of another station returns 409.

**200** StationResponse. **404** `Station not found`.

### DELETE `/stations/:id`

**200** the deactivated StationResponse. **404** `Station not found`.

---

## 5. Cars

Base path: `/cars`. Every route needs a JWT. The *main owner* is `car.owner`. A *co-owner* has a car-ownership record. A *driver* is in `car.drivers`.

Access rules:
- Strangers get **404** for a car (so ids cannot be probed).
- Co-owners and drivers get **403** `Only the main owner can change this car` on write routes.

**CarResponse** (main owner and admin)
```json
{
  "id": "665f...", "model": "Camry", "brand": "Toyota", "licensePlate": "ABC1234",
  "vehicleCategory": "sedan", "fuelType": "gasoline_91",
  "lifeTimeKilometers": 12000, "tankCapacity": 60,
  "image": "/uploads/car-models/....png", "isActive": true,
  "driverIds": ["..."], "ownerId": "...",
  "isGpsEnabled": false, "gpsId": "G-1", "nfcId": "04:A2:...",
  "createdAt": "...", "updatedAt": "..."
}
```

**Restricted car** (co-owners and drivers, on `GET /cars/:id` and `GET /cars/me/driving`): the same, without `driverIds`, `gpsId` and `nfcId`. `nfcId` pays for fuel, so it is never shown to them. `GET /cars/driving` also leaves out `gpsId` and `nfcId` (G-38).

**CarSummary** (QR route): `id, model, brand, licensePlate, vehicleCategory, fuelType, lifeTimeKilometers, tankCapacity, image, isActive`.

The `image` is set by the server from the brand and model (a shared model image). It cannot be sent.

### Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| POST | `/cars` | JWT | Create my car |
| GET | `/cars/me` | JWT | Cars I own, **paged** |
| GET | `/cars/me/driving` | JWT | Cars I drive, **paged** |
| GET | `/cars/driving` | JWT | Cars I drive, with the owner and drivers populated (B-05); never `nfcId` or `gpsId` (G-38) |
| GET | `/cars/qr/:qrCode` | JWT | Car summary by QR code |
| GET | `/cars/:id` | JWT | One car |
| PUT | `/cars/:id` | JWT (main owner) | Update my car |
| DELETE | `/cars/:id/tag` | JWT (main owner) | Unpair the car's NFC tag (B-26) |
| DELETE | `/cars/:id/drivers/:driverId` | JWT (main owner) | Remove a driver from the car |
| DELETE | `/cars/:id` | JWT (main owner) | Delete my car |
| POST | `/cars/admin` | Admin | Create a car for any owner |
| GET | `/cars/admin/owner/:id` | Admin | Cars of an owner, **paged** |
| PUT | `/cars/admin/:id` | Admin | Update any car, incl. device ids |
| DELETE | `/cars/admin/:id` | Admin | Delete any car |

### POST `/cars`

```json
{
  "model": "Camry",
  "brand": "Toyota",
  "licensePlate": "ABC1234",
  "vehicleCategory": "sedan",
  "fuelType": "gasoline_91",
  "lifeTimeKilometers": 12000,
  "isActive": true,
  "tankCapacity": 60
}
```

Required: `model`, `brand`, `licensePlate`, `vehicleCategory`, `fuelType`, `lifeTimeKilometers`, `tankCapacity`. Optional: `isActive`, `ownershipCategory`, `nfcId`. The owner is the caller. Also creates the owner's ownership record (category `private` unless given).

`nfcId` (B-26, 2026-12-16) is the UID of the car's NFC tag, scanned by the owner in the app: device id pattern (2.4), trimmed and upper-cased by the server, unique across live cars. Leave it out for a car without a tag.

**201** CarResponse. **404** owner not found. **409** `FUEL_PLATE_TAKEN` `A car with this license plate already exists`, or `FUEL_DEVICE_TAKEN` `This NFC tag is already assigned to a car`.

### GET `/cars/qr/:qrCode`

The QR code is the car's `nfcId` (pattern in 2.4). Only the main owner, a co-owner or a driver gets the car. Inactive cars and strangers get **404** `Car not found`.

**200** CarSummary.

### PUT `/cars/:id`

Same fields as create, all optional, without `owner`; `nfcId` pairs or replaces the tag (B-26). A changed `brand` or `model` also changes `image`. **200** CarResponse. **403** not the main owner. **409** `FUEL_PLATE_TAKEN` or `FUEL_DEVICE_TAKEN`.

### DELETE `/cars/:id/tag`

B-26. Unpairs the car's NFC tag; the car can't be fueled until a tag is paired again, and the tag can be paired with another car. **200** CarResponse without `nfcId`. **403** `FUEL_NOT_CAR_OWNER` for a co-owner or driver. **404** for anyone else, or a deleted car.

### DELETE `/cars/:id/drivers/:driverId`

Takes one driver off the car. **200** CarResponse. **404** `Driver is not assigned to this car`.

### DELETE `/cars/:id`

Deletes the car with all its ownerships, its unanswered (`sent`) driver invitations and its pending transfer request, in one transaction. The delete is soft (B-18): the plate and the NFC tag (B-26) are released, so they can be used on another car. **409** `FUEL_CAR_SESSION_ACTIVE` while a fueling session is open. **200** the deleted CarResponse.

### POST `/cars/admin`

Same body as create, plus `owner` (ObjectId, required). **201** CarResponse.

### PUT `/cars/admin/:id`

All fields of `PUT /cars/:id` plus:

| Field | Type | Rule |
| --- | --- | --- |
| `isGpsEnabled` | boolean | |
| `gpsId` | string | device id pattern, unique |
| `nfcId` | string | also on the owner routes since B-26: device id pattern, unique; this is the QR code and the tag a driver scans |

**200** CarResponse. **404** `Car not found`. **409** `This NFC tag is already assigned to a car` / `This GPS tracker is already assigned to a car`.

---

## 6. Car ownerships and transfer requests

Base path: `/car-ownerships`.

A *car ownership* links a user to a car with a free-text category. The main owner's record cannot be deleted, only transferred. A car keeps at least one ownership.

A *transfer request* moves the car's main ownership. The main owner sends it, the new owner accepts or rejects, the sender may cancel. It expires after **7 days**. Only one pending request per car.

**CarOwnershipResponse**
```json
{ "id": "...", "ownerId": "...", "carId": "...", "category": "private", "createdAt": "...", "updatedAt": "..." }
```

**CarTransferRequestResponse**
```json
{
  "id": "...", "carId": "...", "fromOwnerId": "...", "toOwnerId": "...",
  "keepDrivers": false, "status": "pending",
  "expiresAt": "...", "createdAt": "...", "updatedAt": "..."
}
```

Lists show an overdue `pending` request as `expired`.

### Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/car-ownerships/me` | JWT | My ownerships, **paged** |
| POST | `/car-ownerships/car/:carId/transfer` | JWT (main owner) | Send a transfer request |
| GET | `/car-ownerships/transfers/me/sent` | JWT | Requests I sent, **paged** |
| GET | `/car-ownerships/transfers/me/received` | JWT | Requests sent to me, **paged** |
| PATCH | `/car-ownerships/transfers/:id/accept` | JWT (new owner) | Accept |
| PATCH | `/car-ownerships/transfers/:id/reject` | JWT (new owner) | Reject |
| DELETE | `/car-ownerships/transfers/:id` | JWT (sender) | Cancel a pending request |
| PATCH | `/car-ownerships/:id` | JWT (owner of the record) | Change my category |
| DELETE | `/car-ownerships/:id` | JWT (owner of the record) | Delete my (co-owner) record |
| POST | `/car-ownerships` | Admin | Create an ownership |
| POST | `/car-ownerships/admin/car/:carId/transfer` | Admin | Force a transfer, no request |
| GET | `/car-ownerships/owner/:id` | Admin | Ownerships of a user, **paged** |
| GET | `/car-ownerships/:id` | Admin | One ownership |
| DELETE | `/car-ownerships/admin/:id` | Admin | Delete any ownership |

### POST `/car-ownerships/car/:carId/transfer`

```json
{ "newOwner": "665f...", "keepDrivers": true }
```

| Field | Rule |
| --- | --- |
| `newOwner` | ObjectId of an existing user, not the current owner |
| `keepDrivers` | optional, default `false`. `true`: the car's drivers stay on it and join the new owner's driver list. `false`: they are removed. |

**201** CarTransferRequestResponse (`status: "pending"`).
**403** `Only the main owner can transfer this car`. **404** `Car not found` / `New owner not found`. **409** `User is already the main owner` / `This car already has a pending transfer request`.

### PATCH `/car-ownerships/transfers/:id/accept`

One transaction: the request becomes `accepted`, the car moves, the new owner gets an ownership (category `private`), the old owner's ownership records for the car are deleted, and all the car's open (`sent`) driver invitations are deleted. Drivers follow `keepDrivers`.

**200** CarTransferRequestResponse.
**404** `Transfer request not found` (also when the caller is not the new owner). **409** `Transfer request is no longer pending` / `The car has a new owner, this transfer is stale`. **410** `Transfer request has expired`.

### PATCH `/car-ownerships/transfers/:id/reject` and DELETE `/car-ownerships/transfers/:id`

Same error rules as accept. Reject is for the new owner and sets `rejected`. Delete is for the sender and sets `cancelled`. **200** CarTransferRequestResponse.

### PATCH `/car-ownerships/:id`

```json
{ "category": "work car" }
```

**200** CarOwnershipResponse. **404** `Ownership not found` (missing or not yours).

### DELETE `/car-ownerships/:id`

**200** the deleted CarOwnershipResponse. **404** `Ownership not found`. **409** `The main ownership cannot be deleted, only transferred` / `Cannot delete the car's only ownership`.

### POST `/car-ownerships` (admin)

```json
{ "owner": "665f...", "car": "665f...", "category": "private" }
```

**201** CarOwnershipResponse. **404** `Owner not found` / `Car not found`. **409** `This user already has an ownership of this car`.

### POST `/car-ownerships/admin/car/:carId/transfer` (admin)

Body as the user transfer. The car moves at once and a pending request for the car is cancelled. **201** the new owner's CarOwnershipResponse.

### GET `/car-ownerships/owner/:id`, GET `/car-ownerships/:id`, DELETE `/car-ownerships/admin/:id` (admin)

Read or delete without the ownership check. The same protections on the main and last ownership apply to delete.

---

## 7. Driver invitations

Base path: `/driver-invitations`. A car's main owner invites users to drive it. The driver accepts or rejects. Accepting adds the driver to the car and to the owner's driver list.

**DriverInvitationResponse**
```json
{
  "id": "...", "ownerId": "...", "driverId": "...", "carId": "...",
  "status": "sent", "batchId": null, "createdAt": "...", "updatedAt": "..."
}
```

`batchId` is set only when the invitation was sent in a batch with `maxAccepted`.

### Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| POST | `/driver-invitations` | JWT (main owner) | Invite one driver |
| POST | `/driver-invitations/batch` | JWT (main owner) | Invite several drivers |
| GET | `/driver-invitations/me/sent` | JWT | Invitations I sent, **paged**, `status` filter |
| GET | `/driver-invitations/me/received` | JWT | Invitations I received, **paged**, `status` filter |
| GET | `/driver-invitations/:id` | JWT (owner or driver) | One invitation |
| PUT | `/driver-invitations/:id/accept` | JWT (driver) | Accept |
| PUT | `/driver-invitations/:id/reject` | JWT (driver) | Reject |
| DELETE | `/driver-invitations/:id` | JWT (owner) | Withdraw a `sent` invitation |
| GET | `/driver-invitations/admin` | Admin | All invitations, **paged**, `status` filter |
| DELETE | `/driver-invitations/admin/:id` | Admin | Delete any invitation |

### POST `/driver-invitations`

```json
{ "driver": "665f...", "car": "665f..." }
```

The inviting owner is the caller.

**201** DriverInvitationResponse.
**400** `Owner cannot invite themselves`. **403** `Only the main owner can invite drivers`. **404** `Car not found` / `Driver not found` (`data.driverIds`). **409** `Driver is already assigned to this car` / `A pending invitation already exists` (`data.driverIds`).

### POST `/driver-invitations/batch`

```json
{ "car": "665f...", "drivers": ["665f...", "665f..."], "maxAccepted": 1 }
```

| Field | Rule |
| --- | --- |
| `car` | ObjectId |
| `drivers` | 1 to 100 ObjectIds, no duplicates |
| `maxAccepted` | optional integer, 1 to `drivers.length`. Only the first `maxAccepted` drivers to accept join; the other invitations then become `expired`. Without it, every invitation can be accepted. |

All or none: one driver that is already on the car or already has a pending invitation fails the whole batch.

**201**
```json
{ "batchId": "..." , "maxAccepted": 1, "invitations": [ DriverInvitationResponse, ... ] }
```
`batchId` and `maxAccepted` are `null` without a limit.

Errors as for a single invite, plus **400** `maxAccepted cannot be more than the number of invited drivers` / `Drivers must not contain duplicates`. The 409 and 404 bodies list the drivers at fault in `data.driverIds`.

### PUT `/driver-invitations/:id/accept`

One transaction: invitation `accepted`, a batch slot taken (the last slot expires the batch's other `sent` invitations), driver added to the car (only while the inviting owner still owns it), driver added to the owner's list.

**200** DriverInvitationResponse.
**404** `Driver invitation not found` (also for a different driver). **409** `Car has a new owner, invitation is stale` (the invitation is then marked `expired`) / `Driver invitation already accepted|rejected` / `A concurrent change blocked the accept, try again`. **410** `Driver invitation has expired` (batch full or expired).

### PUT `/driver-invitations/:id/reject`

**200** DriverInvitationResponse (`rejected`). Same 404 / 409 / 410 rules.

### DELETE `/driver-invitations/:id`

The owner withdraws an invitation that is still `sent`. The record is deleted and returned. **200** DriverInvitationResponse. **404** / **409** / **410** as above.

### GET `/driver-invitations/:id`

**200** DriverInvitationResponse. **404** for anyone but the owner and the invited driver.

---

## 8. Owner drivers

Base path: `/owner-drivers`. One list per owner with the drivers that owner works with. Users gain drivers only through accepted invitations; direct writes are admin only.

**OwnerDriversResponse**
```json
{ "id": "...", "ownerId": "...", "driverIds": ["..."], "createdAt": "...", "updatedAt": "..." }
```

### Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/owner-drivers/me` | JWT | My driver ids |
| GET | `/owner-drivers/me/owners` | JWT | Ids of owners who have me as a driver |
| DELETE | `/owner-drivers/me/drivers/:driverId` | JWT | Remove a driver from my list and all my cars |
| POST | `/owner-drivers/admin` | Admin | Create a list |
| GET | `/owner-drivers/admin` | Admin | All lists, **paged** |
| GET | `/owner-drivers/admin/owner/:ownerId` | Admin | List of one owner |
| GET | `/owner-drivers/admin/:id` | Admin | One list by id |
| POST | `/owner-drivers/admin/owner/:ownerId/drivers` | Admin | Add a driver (idempotent) |
| DELETE | `/owner-drivers/admin/owner/:ownerId/drivers/:driverId` | Admin | Remove a driver |
| DELETE | `/owner-drivers/admin/:id` | Admin | Delete a list |

### GET `/owner-drivers/me` and `/owner-drivers/me/owners`

**200** `{ "driverIds": ["..."] }` and `{ "ownerIds": ["..."] }`. Empty arrays when there are none.

### DELETE `/owner-drivers/me/drivers/:driverId`

In one transaction, removes the driver from the list and from every car the caller owns, so the driver can no longer pay with the caller's wallet. **200** OwnerDriversResponse. **404** `Owner drivers not found` / `Driver is not assigned to this owner`.

### POST `/owner-drivers/admin`

```json
{ "owner": "665f...", "drivers": ["665f..."] }
```

`drivers` is optional (max 100, unique). **201** OwnerDriversResponse. **400** `Owner cannot be one of their own drivers` / duplicates. **404** `Owner not found` / `Driver not found`. **409** `Owner drivers already exist for this owner`.

### POST `/owner-drivers/admin/owner/:ownerId/drivers`

```json
{ "driver": "665f..." }
```

Creates the list on first use. Adding a driver already in the list changes nothing. **201** OwnerDriversResponse.

### DELETE routes (admin)

Removing a driver (`.../drivers/:driverId`) or deleting a list (`/admin/:id`) also takes those drivers off the owner's cars. **200** the OwnerDriversResponse before the change for delete, after it for remove.

---

## 9. Payment verification

Base path: `/payment-verification` (singular). A verification is one fueling session. The driver scans the car's NFC tag at the station, uploads three photos with readings, and completes. If everything matches, the server accepts it and creates a fuel transaction that the owner pays through the wallet ledger.

The driver is the main owner or one of the car's drivers. The **car owner** at the start of the session (`carOwnerIdSnapshot`) is the one who pays.

### 9.1 Driver steps

```
POST /                      -> nfc-scanned
POST /:id/dashboard-before  -> dashboard-before-fueling
POST /:id/pump-reading      -> pump-reading-captured
POST /:id/dashboard-after   -> dashboard-after-fueling
POST /:id/complete          -> accepted | rejected
                               (manual mode: manual-review-pending)
```

- Each upload route needs the session to be at the matching step, else **409** `Payment verification step is out of order`.
- A session idle for more than 30 minutes (env `CIRO_FUEL_PAYMENT_VERIFICATION_SESSION_TTL_MS`) becomes `expired` and answers **410** `Payment verification session expired`. A background job also expires abandoned sessions every 10 minutes.
- A car can have only one active session. Starting a new one frees the slot of an abandoned one.
- Evidence of `expired` and `rejected` sessions is deleted after 30 days.

**PaymentVerificationResponse**
```json
{
  "id": "...", "carId": "...", "driverId": "...", "stationId": "...",
  "status": "accepted",
  "carDashboardImageBefore": "/payment-verification/<id>/images/dashboard-before",
  "pumper_image": "/payment-verification/<id>/images/pump",
  "carDashboardImageAfter": "/payment-verification/<id>/images/dashboard-after",
  "fuelType": "gasoline_91", "liters": 40.5, "unitPrice": 2.18, "totalAmount": 88.29,
  "authoritativeUnitPrice": 2.18, "calculatedTotalAmount": 88.29,
  "currentTankLevelLiters": 10,
  "rejectionReasons": [],
  "carFuelTypeSnapshot": "gasoline_91", "carTankCapacitySnapshot": 60,
  "carOwnerIdSnapshot": "...", "stationFuelTypesSnapshot": ["gasoline_91"],
  "completedAt": "...",
  "manualReview": { "requestedAt": "...", "reason": "...", "expiresAt": "...", "decidedAt": "...", "approvedLiters": 40.5, "note": "..." },
  "createdAt": "...", "updatedAt": "..."
}
```

Image fields hold the authenticated image route, never a file name. Fields not yet set are absent. `manualReview` is present only in manual mode.

### 9.2 Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| POST | `/payment-verification` | JWT (driver) | Start a session |
| GET | `/payment-verification/me` | JWT | My sessions as a driver, **paged** |
| GET | `/payment-verification/owner/reviews` | JWT (car owner) | Manual reviews waiting for me, **paged** |
| GET | `/payment-verification/owner/reviews/:id` | JWT (car owner) | One manual-review session |
| GET | `/payment-verification/:id` | JWT (driver) | One of my sessions |
| GET | `/payment-verification/:id/images/:type` | JWT (driver or car owner) | Download an evidence photo |
| POST | `/payment-verification/:id/dashboard-before` | JWT (driver) | Step 2 photo |
| POST | `/payment-verification/:id/pump-reading` | JWT (driver) | Step 3 photo and readings |
| POST | `/payment-verification/:id/dashboard-after` | JWT (driver) | Step 4 photo and tank level |
| POST | `/payment-verification/:id/complete` | JWT (driver) | Finish the session |
| POST | `/payment-verification/:id/manual-review` | JWT (driver) | Switch to manual verification |
| POST | `/payment-verification/:id/manual-review/approve` | JWT (car owner) | Approve with liters |
| POST | `/payment-verification/:id/manual-review/reject` | JWT (car owner) | Reject |

All routes return **200** except `POST /payment-verification`, which returns **201**.

### POST `/payment-verification`

```json
{ "nfcId": "04:A2:...", "lng": 46.6753, "lat": 24.7136 }
```

`nfcId` max 64 chars. The server finds the active car with this tag and the nearest active station **within 10 m** of `lng`/`lat`.

**201** PaymentVerificationResponse (`nfc-scanned`).
**403** `Driver is not assigned to this car`. **404** `Car not found` / `No active station within 10 meters of this location`. **409** `Car fuel type is not configured` / `Car tank capacity is not configured` / `This car already has an active verification session`.

### POST `/payment-verification/:id/dashboard-before`

`multipart/form-data`: `file` (image, required).

**200** PaymentVerificationResponse (`dashboard-before-fueling`). **400** `Image file is required` / `Unsupported image type: ...` / `File content does not match a supported image type`.

### POST `/payment-verification/:id/pump-reading`

`multipart/form-data`:

| Field | Type | Rule |
| --- | --- | --- |
| `file` | image | required |
| `fuelType` | `FuelTypes` | required unless manual |
| `liters` | number | 0.001 to 500, at most 3 decimals; required unless manual |
| `unitPrice` | number | at least 0.001, at most 3 decimals; required unless manual |
| `totalAmount` | number | 0.01 to 100000, at most 2 decimals; required unless manual |

Without all four readings the call returns **400** `Readings are required unless manual verification was requested`. In manual mode, readings that are sent are kept as hints.

**200** PaymentVerificationResponse (`pump-reading-captured`).

### POST `/payment-verification/:id/dashboard-after`

`multipart/form-data`: `file` (image, required) and `currentTankLevelLiters` (number, 0 to 500, at most 3 decimals; required unless manual).

`currentTankLevelLiters` is the tank level **before fueling**, in liters. It must not exceed the car's tank capacity. It feeds the tank-space check.

**200** PaymentVerificationResponse (`dashboard-after-fueling`). **400** `Current tank level cannot exceed the car tank capacity of N liters`.

### POST `/payment-verification/:id/complete`

No body. The server compares the readings with the car, the station and the official price. It uses prices and stations straight from the database.

The session is **rejected** (`status: rejected`, reasons in `rejectionReasons`) when any check fails:

| Reason | Check |
| --- | --- |
| `car-fuel-type-mismatch` | pump fuel type differs from the car's |
| `station-fuel-type-unsupported` | station does not sell that fuel |
| `fuel-volume-exceeds-tank-capacity` | liters above the tank capacity |
| `fuel-volume-exceeds-tank-space` | liters above `capacity - level before + 5% of capacity` |
| `unit-price-mismatch` | pump price differs from the official price (3 decimals) |
| `total-amount-mismatch` | pump total differs from `liters x official price` (rounded to cents) |

Otherwise it is **accepted**: a fuel transaction is created and payment is queued (section 10). The call does not wait for the payment.

Retrying `complete` on an accepted session finishes a hand-off that did not complete, and returns the session. In manual mode, `complete` moves the session to `manual-review-pending` (section 9.3).

**200** PaymentVerificationResponse.
**403** `Driver is no longer assigned to this car` (session expires). **409** `Payment verification step is out of order` / `Required verification evidence is missing` / `The car changed owner during verification; start again` (session expires). **503** `Fuel price is not configured for this fuel type`.

### GET `/payment-verification/:id/images/:type`

`:type` is `dashboard-before`, `pump` or `dashboard-after`. Returns the **binary image** (not the JSON envelope) with `Content-Type` of the stored file, `Cache-Control: private, no-store` and `X-Content-Type-Options: nosniff`. Allowed for the session's driver and the car owner.

**400** `Unknown image type`. **404** `Payment verification not found` / `Image has not been uploaded yet` / `Image not found`.

### GET `/payment-verification/:id`

**200** PaymentVerificationResponse. **404** `Payment verification not found` (not your session).

### GET `/payment-verification/me`

**200** paged list of PaymentVerificationResponse, newest first.

### 9.3 Manual verification

Used when the app cannot read the pump photo. The owner reads the liters from the photo and is charged at the **official price** of the car's fuel type.

1. Driver calls `POST /:id/manual-review` at any step. The remaining photo steps then take photos **without** readings.
2. Driver calls `complete`. The session becomes `manual-review-pending`. The owner gets a push notification (`ciroFuel.manualReviewRequested`). The owner has **10 minutes** (env `CIRO_FUEL_MANUAL_REVIEW_TTL_MS`) to decide. The car's slot stays taken meanwhile.
3. Owner approves or rejects. The driver gets a push (`ciroFuel.manualReviewDecided`).

#### POST `/payment-verification/:id/manual-review` (driver)

```json
{ "reason": "Pump display is broken" }
```

`reason` optional, max 500 chars, trimmed. Repeating the call changes nothing. **200** PaymentVerificationResponse with `manualReview.requestedAt`.

**409** `Payment verification is already complete` / `Payment verification is awaiting the car owner's review`. **410** session expired.

#### GET `/payment-verification/owner/reviews` and `/owner/reviews/:id` (car owner)

The list holds the owner's cars' reviews that still wait for a decision. The single route also returns decided ones. **404** `Payment verification not found`.

#### POST `/payment-verification/:id/manual-review/approve` (car owner)

```json
{ "liters": 40.5 }
```

`liters` 0.001 to 500, at most 3 decimals, not above the car's tank capacity at the time of the session. The session becomes `accepted` and a transaction is created with `calculatedTotalAmount = liters x official price`. Retrying a decided approval finishes the hand-off.

**200** PaymentVerificationResponse.
**400** liters above tank capacity. **404** not found. **409** `Manual review is already decided` / `Payment verification is not awaiting manual review` / `The car changed owner during verification; start again`. **410** `The car owner did not decide in time; start again`.

#### POST `/payment-verification/:id/manual-review/reject` (car owner)

```json
{ "note": "Photo is unreadable" }
```

`note` optional, max 500 chars. Status becomes `rejected` with reason `manual-review-rejected`. Nothing is charged. Same error rules as approve.

---

## 10. Ciro Fuel transactions

Base path: `/ciro-fuel-transactions`. A transaction is created when a verification is accepted. A BullMQ worker then charges the owner's ledger wallet (hold, transfer, settle). Poll the transaction to see the result.

Transaction ids are **UUIDs**.

**CiroFuelTransactionResponse** (owner and driver)
```json
{
  "id": "0b6f6f0e-....",
  "amountPaid": 88.29, "amountHalalas": 8829, "amountRefueled": 40.5,
  "stationId": "...", "carId": "...", "driverId": "...", "ownerId": "...",
  "paymentVerificationId": "...",
  "fuelType": "gasoline_91",
  "status": "completed",
  "transferSucceededAt": "...",
  "createdAt": "...", "updatedAt": "..."
}
```

**Admin response** adds payment internals:

| Field | Meaning |
| --- | --- |
| `paymentProcessingStartedAt` | when a worker last claimed the payment |
| `paymentAttempt` | number of claims |
| `transferProviderReference` | reference of the card transfer, when it succeeded |
| `failureReason` | a `PaymentFailureReason`, when `status` is `failed` |

### Status flow

`pending` -> `processing` -> `completed` or `failed`. A `failed` payment is not retried. Reasons: `INSUFFICIENT_BALANCE`, `WALLET_FROZEN`, `LEDGER_REJECTED`, `INVALID_AMOUNT`, `MAX_ATTEMPTS`. A recovery sweep creates missing transactions of accepted verifications and queues stuck payments again, so a crash does not lose a payment.

### Routes

| Method | Path | Auth | Purpose |
| --- | --- | --- | --- |
| GET | `/ciro-fuel-transactions/me` | JWT | Fuel I paid for as car owner, **paged** |
| GET | `/ciro-fuel-transactions/me/driven` | JWT | Fuel I pumped as driver, **paged** |
| GET | `/ciro-fuel-transactions/:id` | JWT (owner or driver) | One transaction (UUID) |
| GET | `/ciro-fuel-transactions/admin/owner/:id` | Admin | Transactions of an owner (ObjectId), **paged**, admin shape |
| GET | `/ciro-fuel-transactions/admin/:id` | Admin | One transaction (UUID), admin shape |

**200** on all. `GET /:id` returns **404** `Fuel transaction not found` for anyone but the owner and the driver. A malformed UUID returns **400**.

The wallet balance after payment is read from `GET /wallet/me` (wallet module).

---

## 11. End-to-end flows

### 11.1 Fueling

1. Admin sets prices (`PUT /fuel-prices`), creates a station (`POST /stations`) and assigns the car's NFC tag (`PUT /cars/admin/:id` with `nfcId`).
2. Owner creates a car (`POST /cars`) and funds the wallet (dev: `POST /dev/wallet/simulate/top-up`).
3. Driver: `POST /payment-verification` -> `dashboard-before` -> `pump-reading` -> `dashboard-after` -> `complete`.
4. Client polls `GET /ciro-fuel-transactions/me` (owner) or `/me/driven` (driver) until `status` is `completed` or `failed`.

### 11.2 Adding a driver

1. Owner: `POST /driver-invitations` (or `/batch`).
2. Driver: `GET /driver-invitations/me/received?status=sent`, then `PUT /:id/accept`.
3. Driver now sees the car in `GET /cars/me/driving` and can start verifications.
4. Owner removes the driver with `DELETE /cars/:id/drivers/:driverId` (one car) or `DELETE /owner-drivers/me/drivers/:driverId` (all cars).

### 11.3 Selling a car

1. Main owner: `POST /car-ownerships/car/:carId/transfer` with `keepDrivers`.
2. New owner: `GET /car-ownerships/transfers/me/received`, then `PATCH /transfers/:id/accept`.
3. The old owner's open verifications for the car end with `409 The car changed owner during verification; start again`.

### 11.4 Manual verification

See 9.3. Driver: `manual-review` -> upload photos -> `complete`. Owner: `GET /owner/reviews` -> `approve` or `reject`.
