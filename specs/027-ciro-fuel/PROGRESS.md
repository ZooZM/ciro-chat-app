# 027 Ciro Fuel: autonomous run progress

Branch `feat/027-ciro-fuel` in both repos (app: this repo; backend: `../ciro-app-backend-local`). Nothing pushed, `main` untouched, nothing deployed.

This file is updated after every phase. Sections: **Done**, **Skipped / needs your decision**, **Failing tests**, **Check on a real device**, **Notes**.

## Done
- Phase 1 (setup) and Phase 2 (foundation): packages, iOS/Android platform config, error mapping, `FuelApi`, `ciro_fuel.db`, logout step 8, wallet-home "Ciro Fuel" tile and placeholder fuel home. Screenshots in `screenshots/phase-1/`. Phase 2 has no screen of its own (data layer only), so it shares those two shots.
- Phase 3 (backend US1, B-01..B-25, branch `feat/027-ciro-fuel` in `../ciro-app-backend-local`): 251 unit tests and 15 e2e tests pass. No screens (backend only), so no screenshots; the local backend was used to log in for the simulator walkthroughs.

- Phase 4.1 (smart camera, T067-T108 except the real-device tasks): `ScanCamera`, frame gate, crop, ML Kit pipeline, parsers, stabilizer, evidence encoder, QR reader, capture cubits, overlays, locked-values panel, tips sheet, capture views, `StepRequestBuilder`, the lab page (`fuelSmartCameraLab`, dev tools only) and `eval_test.dart`. All unit and widget tests pass. The OCR parser fixtures are **synthetic** (hand-made from the research rules): they prove the rules, not real ML Kit output.
- Phases 4.2–4.5 (T113–T146): data/rules/devices/repositories (committed earlier), then the start page (NFC tap or QR → location → start), `FuelSessionCubit` + the session host page (`/wallet/fuel/session/:sessionId`, one route for all steps, resume from the cache, expiry view, close dialog, finishing view), fuel-to-ask step, and the steps sent to the server (dashboard before, pump with warnings, dashboard after with the gauge picker, `complete`, **Finish** retry). Result view is a placeholder until 4.6.
- Phases 4.6–4.7 (T147–T157): `FuelResultCubit` (follows `watchSession`, `BackoffPoller` only triggers `refreshSession`, pauses in the background, stops on a final status, releases the session), result view (accepted with live payment chip, rejected with all FR-053 reasons, payment failed with the wallet-empty line, Start again), `FuelHomeCubit` + home page (Start fueling, resume banner), lab-page **Read tag**, `fuel.result.*` / `fuel.reasons.*` / `fuel.payment_status.*` / `fuel.home.*` strings in en and ar. T158 (device walkthrough of quickstart §4 and the SC measurements) stays open: see below.

- Phase 4 simulator walkthrough (`screenshots/phase-4/`, English): fuel home with the resume banner (B-13), fuel-to-ask with the published price, the close dialog, the pump camera with no camera on the simulator (error view), the accepted result "Waiting to pay" → "Paid" updating on its own, payment failed with "the owner's wallet didn't have enough money", and a rejected session with both reasons. The data was seeded straight into a local Mongo (car, station, prices, one session per scenario). The camera steps, the NFC tap and the QR scan cannot run on the simulator, so they are on the real-device list. I did not take Arabic simulator screenshots (changing language there needs a restart); Arabic is covered by the widget tests for every screen.

- Phase 5 (backend US2, T159–T164, branch `feat/027-ciro-fuel` in `../ciro-app-backend-local`): B-03 `JwtAuthGuard` on every fuel route, `@Self` guard for `:ownerId` / body `owner`, record guards (car owner or drivers, ownership, owner-driver, invitation parties, transaction parties), `AdminKeyGuard` on station writes, `PUT /fuel-prices` and `PUT /cars/admin/:id`. B-17 `ownershipCategory` (default `private`). B-18 `plateKey` (Arabic letters and digits folded to Latin/ASCII, unique, `FUEL_PLATE_TAKEN` 409), `tankCapacity` ≥ 1, soft delete (`deletedAt`, `isActive:false`, hidden from lists, plate freed, still readable by id for history), delete refused during an open session (`FUEL_CAR_SESSION_ACTIVE`), startup backfill of `plateKey` and drop of the old unique `licensePlate_1` index. 761 unit tests (guards spec checks that every route has a JWT or admin-key guard) and 167 e2e tests pass; the fuel e2e gained 401 / 403 / admin-key / duplicate-plate / delete-guard cases. No screens, so no screenshots.

## Skipped / needs your decision
- T005 portal step: enabling "NFC Tag Reading" on the App ID and refreshing the provisioning profiles is manual.
- iOS floor raised 14.0 → 15.5 (plan Risk #2 sign-off). Done because ML Kit cannot build below it. Revert in `ios/Podfile` + `project.pbxproj` if you decide otherwise.

## Failing tests
- App: `test/features/auth/presentation/bloc/auth_cubit_test.dart` (3 tests: verifyAuthStatus, submitOtp, logOut) failed before this feature. The older test says so itself. They need `CallRecordingCubit` registered in `getIt`.
- Backend: 5 `src/modules/translation/**` suites fail to load, and `test/app.e2e-spec.ts` for the same reason (`Cannot find module 'src/modules/transactions/schema/transaction.schema'`). Not related to this feature.

## Check on a real device
- **T067** Rotation rule (landscape buffer → `sensorOrientation`, iOS pre-rotates BGRA crops): confirm the odometer reads upright on one Android and one iPhone.
- **T109** Collect real ML Kit samples with the lab page (release build, `--dart-define=ENABLE_DEV_TOOLS=true`): 20 dashboards and 20 pump displays from 3+ stations, into `test/features/ciro_fuel/data/ocr/fixtures/eval/`; turn at least 70 into parser fixtures.
- **T110 / T111** Performance on a mid-range Android and the oldest supported iPhone: UI-isolate p90 ≤ 8 ms, ~5 fps, smooth preview. Move the crop to an isolate only if over budget.
- **T112** ML Kit go / no-go (lock ≤ 5 s in 90 % of attempts, ≥ 98 % accuracy) using `eval_test.dart`.
- Camera permission, torch, backgrounding the app while scanning (camera released, scan resumes), portrait lock, haptic on lock.
- **Start flow** (T126–T132): real NFC tap on Android and iPhone (reading `ciro:car:<id>` / the tag UID), "NFC off" → Open NFC settings, QR scan of a car code with `mobile_scanner`, location permission denied / services off → Settings link, partner-station and 30 m check against a real station.
- **Session host**: closing the app mid-session and reopening resumes at the right step; Android back and the iOS swipe-back open the close dialog; capture views keep the camera released when the app goes inactive.
- **Steps**: real pump display and dashboard reads; the evidence photo upload (multipart, ≤ 1,600 px JPEG) against a deployed backend with B-01.
- **Result**: the payment chip moves pending → processing → completed on its own on a phone with B-02 deployed; backgrounding the app stops the polls and coming back polls at once; a rejected session and a payment failed with `insufficient_balance` show the right text in en and ar.
- **T158**: quickstart §4 steps 1–12 on a device against the Phase 3 backend, and the SC-001 / SC-008 / SC-009 / SC-011 measurements.
- **Phase 5 deploy note**: B-18 drops the old unique index `licensePlate_1` and back-fills `plateKey` when the backend starts. Check on staging that no two existing cars fold to the same plate (the backfill logs a warning and skips the later one). Old cars without `ownershipCategory` read as `private`.
- (the list grows with each phase)

## Notes
- T017 is left **unchecked**. Done: `flutter analyze` and `flutter test` pass (apart from the 3 old failures above), debug iOS simulator build and debug Android APK (`app-debug.apk`, 420 MB) build, app runs on the Apple Silicon simulator. NOT done: release `--split-per-abi` / `.ipa` builds and the size comparison against `main`, the `link_to_parent_scan_page.dart` QR check on a device, and the sign-offs (they need you).
- Simulator login: the simulator would not accept typed digits from my tooling (the app's phone field filters out the Arabic-Indic digits the software keyboard offered), so for walkthroughs I used a **temporary, uncommitted** dev shim in `lib/main.dart` (`DEV_ACCESS` etc. via `--dart-define`) plus a local backend on :3000 and a local `mongod` on :27037 (Docker Desktop hung on an error dialog partway through). I point the app `.env` `API_URL` at `http://localhost:3000` during the run and restore it at the end. The shim is removed before every commit.
- The contract says unknown multipart fields are "silently dropped". The backend's `main.ts` sets `forbidNonWhitelisted: true`, so unknown fields give **400**. The app must only send B-01 fields (odometer, DTE, `ocrRaw`, QR value) to a backend that has B-01. This branch has it.
- B-01 fix found on the way: `PUT /cars/admin/:id` (and any partial car update) threw 500 because the `licensePlate` setter ran on `undefined`. Fixed in `car.schema.ts`.
- Docker was not running. I started Docker Desktop; it also restarted your old `chat-app-backend`, `chat-mongo`, `chat-redis` containers (ports 3008 and 27018). I did not touch them. For this feature I use my own Mongo container `fuel027-mongo` on port 27027.
