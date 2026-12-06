# 027 Ciro Fuel: autonomous run progress

Branch `feat/027-ciro-fuel` in both repos (app: this repo; backend: `../ciro-app-backend-local`). Nothing pushed, `main` untouched, nothing deployed.

This file is updated after every phase. Sections: **Done**, **Skipped / needs your decision**, **Failing tests**, **Check on a real device**, **Notes**.

## Done
- Phase 1 (setup) and Phase 2 (foundation): packages, iOS/Android platform config, error mapping, `FuelApi`, `ciro_fuel.db`, logout step 8, wallet-home "Ciro Fuel" tile and placeholder fuel home. Screenshots in `screenshots/phase-1/`. Phase 2 has no screen of its own (data layer only), so it shares those two shots.
- Phase 3 (backend US1, B-01..B-25, branch `feat/027-ciro-fuel` in `../ciro-app-backend-local`): 251 unit tests and 15 e2e tests pass. No screens (backend only), so no screenshots; the local backend was used to log in for the simulator walkthroughs.

## Skipped / needs your decision
- T005 portal step: enabling "NFC Tag Reading" on the App ID and refreshing the provisioning profiles is manual.
- iOS floor raised 14.0 → 15.5 (plan Risk #2 sign-off). Done because ML Kit cannot build below it. Revert in `ios/Podfile` + `project.pbxproj` if you decide otherwise.

## Failing tests
- App: `test/features/auth/presentation/bloc/auth_cubit_test.dart` (3 tests: verifyAuthStatus, submitOtp, logOut) failed before this feature. The older test says so itself. They need `CallRecordingCubit` registered in `getIt`.
- Backend: 5 `src/modules/translation/**` suites fail to load (`Cannot find module 'src/modules/transactions/schema/transaction.schema'`). Not related to this feature.

## Check on a real device
(filled in at the end)

## Notes
- T017 is left **unchecked**. Done: `flutter analyze` and `flutter test` pass (apart from the 3 old failures above), debug iOS simulator build and debug Android APK (`app-debug.apk`, 420 MB) build, app runs on the Apple Silicon simulator. NOT done: release `--split-per-abi` / `.ipa` builds and the size comparison against `main`, the `link_to_parent_scan_page.dart` QR check on a device, and the sign-offs (they need you).
- Simulator login: the simulator would not accept typed digits from my tooling (the app's phone field filters out the Arabic-Indic digits the software keyboard offered), so for walkthroughs I used a **temporary, uncommitted** dev shim in `lib/main.dart` (`DEV_ACCESS` etc. via `--dart-define`) plus a local backend on :3000 and a local `mongod` on :27037 (Docker Desktop hung on an error dialog partway through). I point the app `.env` `API_URL` at `http://localhost:3000` during the run and restore it at the end. The shim is removed before every commit.
- The contract says unknown multipart fields are "silently dropped". The backend's `main.ts` sets `forbidNonWhitelisted: true`, so unknown fields give **400**. The app must only send B-01 fields (odometer, DTE, `ocrRaw`, QR value) to a backend that has B-01. This branch has it.
- B-01 fix found on the way: `PUT /cars/admin/:id` (and any partial car update) threw 500 because the `licensePlate` setter ran on `undefined`. Fixed in `car.schema.ts`.
- Docker was not running. I started Docker Desktop; it also restarted your old `chat-app-backend`, `chat-mongo`, `chat-redis` containers (ports 3008 and 27018). I did not touch them. For this feature I use my own Mongo container `fuel027-mongo` on port 27027.
