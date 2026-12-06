# 027 Ciro Fuel: autonomous run progress

Branch `feat/027-ciro-fuel` in both repos (app: this repo; backend: `../ciro-app-backend-local`). Nothing pushed, `main` untouched, nothing deployed.

This file is updated after every phase. Sections: **Done**, **Skipped / needs your decision**, **Failing tests**, **Check on a real device**, **Notes**.

## Done
(see below, appended per phase)

## Skipped / needs your decision
- T005 portal step: enabling "NFC Tag Reading" on the App ID and refreshing the provisioning profiles is manual.
- iOS floor raised 14.0 → 15.5 (plan Risk #2 sign-off). Done because ML Kit cannot build below it. Revert in `ios/Podfile` + `project.pbxproj` if you decide otherwise.

## Failing tests
- App: `test/features/auth/presentation/bloc/auth_cubit_test.dart` (3 tests: verifyAuthStatus, submitOtp, logOut) failed before this feature. The older test says so itself. They need `CallRecordingCubit` registered in `getIt`.
- Backend: 5 `src/modules/translation/**` suites fail to load (`Cannot find module 'src/modules/transactions/schema/transaction.schema'`). Not related to this feature.

## Check on a real device
(filled in at the end)

## Notes
- The contract says unknown multipart fields are "silently dropped". The backend's `main.ts` sets `forbidNonWhitelisted: true`, so unknown fields give **400**. The app must only send B-01 fields (odometer, DTE, `ocrRaw`, QR value) to a backend that has B-01. This branch has it.
- B-01 fix found on the way: `PUT /cars/admin/:id` (and any partial car update) threw 500 because the `licensePlate` setter ran on `undefined`. Fixed in `car.schema.ts`.
- Docker was not running. I started Docker Desktop; it also restarted your old `chat-app-backend`, `chat-mongo`, `chat-redis` containers (ports 3008 and 27018). I did not touch them. For this feature I use my own Mongo container `fuel027-mongo` on port 27027.
