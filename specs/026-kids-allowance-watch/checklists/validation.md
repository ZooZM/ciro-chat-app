# Validation Record (026)

Filled in as checks are run. A line says **Not run** until someone has actually run it; nothing here is assumed.

## Automated results (backend, `../chat-app-backend`, 2026-11-18)

| Check | Result |
|---|---|
| `npx jest` (unit) | 602 tests pass in 66 suites. 1 suite cannot load: `ciro-fuel/cars/cars.controller.spec.ts` (baseline failure F7: `@nestjs/mapped-types` is in `package.json` but not installed in this checkout). The two Fuel wallet specs were deleted with the module (T241). |
| `npm run test:e2e` | 141 tests pass in 6 suites: `allowance`, `card-events`, `allowance-load`, `ledger-invariants`, `fuel-migration`, `reels`. 1 suite cannot load: `app.e2e-spec.ts`, same missing package. **Checked on the untouched baseline (`bb0bf2e`): it fails identically there.** |
| `tsc --noEmit` | No errors beyond the 7 that existed at the baseline (all in old spec files or the missing package). |
| `eslint` on this feature's files | Formatting, unused and misuse rules are clean in production code. The typed `no-unsafe-*` rules still report about 600 findings, almost all in spec and e2e files that use mocks and `supertest` bodies. The repo's existing specs report the same class (54 errors in just three of them), so `npm run lint` was not clean before this feature. |

## Automated results (Flutter and watch, this repo, 2026-11-19)

| Check | Result |
|---|---|
| `flutter test` (whole repo) | 743 pass, 11 fail. **The same 11 fail on a clean checkout of the repo's last commit** (`auth_cubit_test` 3, `chat_cubit_deliberate_open_test` 6, `call_cubit_screen_share_test` 1, `call_cubit_history_test` 1): the failing test names are identical, so this feature added none. |
| `flutter analyze` on every path this feature touched, plus its tests | Clean except one `library_prefixes` info on `import ... as IO` in `socket_service.dart`, which was already in the original file. Whole-repo analyze reports 219 findings in code this feature does not own (video call, old tests and similar). |
| New Flutter tests | Cubits, data sources, repositories, models, services, routing and the logout order (`auth_cubit_logout_order_test`), plus 155 widget tests rendering the US1 pages and widgets in en and ar at 2× text on a 360 px screen. They found and fixed 4 real overflow bugs. |
| Watch Swift sources | Compile with `swiftc -emit-module` for `arm64-apple-watchos10.0-simulator` in Swift 5, Swift 6 and Swift 6 with MainActor default isolation (app, complication and tests). 18 XCTest cases that do not need WatchKit run green on the macOS host. `plutil -lint` passes and all 75 localization keys exist in en and ar. |
| Runner Swift (`WatchSessionBridge`, `NotificationActionBridge`, `AppDelegate`) | Compile inside the real Runner target: `flutter build ios --no-codesign` (Release, device) succeeds on 2026-11-19 and both bridges are linked into `Runner.app`. Earlier they had also type-checked against the real Flutter framework. |
| T243 (RTL and large text) | Automated only. The tests use the Ahem test font, which is wider than real fonts, so overflow checks are stricter than on a device. Mirrored icons and Arabic numerals were **not** looked at on a device or simulator. Arabic amounts use Western digits, matching the rest of the app. `LinkToParentScanPage` (camera) has no widget test. |
| T244 (teardown audit) | Every Cubit cancels its subscriptions and timers in `close()`, every page and widget disposes its controllers, `amount_input` uses a controller its page owns, and `AllowanceLocalDataSource.clearAll()` empties the tables without closing its streams (only the test-only `dispose()` does). |

## Watch targets, Xcode build and tests (2026-11-19, watchOS 26.5 installed)

| Check | Result |
|---|---|
| `xcodebuild -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" -destination 'generic/platform=watchOS Simulator' build` | **BUILD SUCCEEDED** (watch app and complication). |
| `flutter build ios --no-codesign` (Release, device) | **Passes**: `build/ios/iphoneos/Runner.app` (145.8 MB). The log says "Watch companion app found". |
| `xcodebuild test -scheme "CiroWatch Watch App" -destination 'platform=watchOS Simulator,name=Ciro Test Watch'` | **TEST SUCCEEDED**: 18 tests, 0 failures (`AllowanceModelsDecodingTests` 7, `MoneyFormattingTests` 5, `TokenRefresherTests` 6) on an Apple Watch Series 11 (46mm) simulator, watchOS 26.5. |
| Built `Runner.app` | `Watch/CiroWatch Watch App.app` embedded; watch bundle id `com.cirochat.zooz.chinaparts.watchkitapp`, companion id `com.cirochat.zooz.chinaparts`, min watchOS 10.0, version 0.1.0 (218) equal to Runner, `WKBackgroundModes` = `remote-notification`; `PlugIns/CiroComplication.appex` (`com.apple.widgetkit-extension`, version 0.1.0); `en.lproj` and `ar.lproj` present. |
| Release settings of both watch targets | `CODE_SIGN_ENTITLEMENTS` point at `CiroWatch.entitlements` (push + App Group) and `CiroComplication.entitlements` (App Group `group.com.cirochat.zooz.chinaparts.watch`). |
| Launch smoke test on the simulator | The watch app installs and opens on "Open Ciro on your iPhone" (not paired state), in English and in Arabic (`-AppleLanguages (ar)`): the text is Arabic and right-aligned, with no crash. Not a paired run: no sign-in, no live figures. |
| Watch app icon | Uses the same 1024×1024 icon as the iPhone app (`ios/CiroWatch Watch App/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, no alpha, identical bytes to the Runner's marketing icon). It compiles into the watch app (`Assets.car` has `AppIcon`, `CFBundleIcons` is set) and the Release device build still passes. Not looked at on a real watch face. |

Two project-file defects were found by the Release build and fixed (both are also in `tasks.md` notes and the watch README):

1. The watch app target inherited `SUPPORTED_PLATFORMS = iphoneos` from Flutter's project-level Release and Profile settings, so it compiled for iOS and failed on `import WatchKit`. It now sets `watchos watchsimulator` on all three configurations. The earlier Debug-only `-target` checks could not catch this.
2. "Embed Watch Content" came after "Thin Binary" and the Pods scripts, which Xcode reports as "Cycle inside Runner" on Release. It now follows "Embed Frameworks".

## Open items (cannot be closed from this machine)

| Item | What is left |
|---|---|
| Push on a physical device | Not done (needs a paired iPhone and Apple Watch). Signing is set up: after the sign-in on 2026-11-19 Xcode created provisioning profiles for the watch app (`aps-environment: development` and App Group `group.com.cirochat.zooz.chinaparts.watch`) and the complication (App Group). The production APNs key and the `aps-environment` switch to `production` for release are still to do. |
| T245 | **Watch part passes** (above). Still open for reasons outside this feature: `flutter test` has 11 failures that are identical on the untouched baseline, `flutter analyze` on the whole repo reports 219 findings in code this feature does not own, and backend `npm run lint` was not clean before this feature (see the table above). The task text says to fix every failure, so this needs a decision: fix those baseline failures here, or accept them as out of scope. |
| T246–T248 | Device measurements, the usability session and the production Mongo cut-over (table below). |

Note on `npm run lint`: it runs with `--fix` and rewrites files repo-wide, so it was not run as written. `eslint --fix` was applied only to files this feature created or that were already prettier-clean.

## SC-004: load and server-side authorization time (T239)

`test/allowance-load.e2e-spec.ts`: 1,000 authorizations (800 across 20 children, plus 100 pairs sent at the same moment for the same child), random amounts and categories. Real replica set (`MongoMemoryReplSet`) and live Redis, single Node process, local laptop. **Indicative only**, as planned.

Correctness assertions all hold in both runs: no approval broke a per-purchase limit or a blocked category; spent today never exceeded the daily limit and always equals the sum of approved purchases; every child's balance equals the funded amount minus the approved purchases and never went below 0.00; every approval has exactly one ledger entry and no decline has one; reconciliation reported `ok` afterwards; no `SERVICE_UNAVAILABLE`. All four decline reasons were exercised.

| Cross-child concurrency | Approved | Declines | p50 | p95 | max | Target p95 ≤ 300 ms |
|---|---|---|---|---|---|---|
| 5 at a time | 350 | `BLOCKED_CATEGORY` 351, `INSUFFICIENT_BALANCE` 149, `OVER_PER_PURCHASE_LIMIT` 124, `OVER_DAILY_LIMIT` 26 | 5 ms | 38 ms | 71 ms | met |
| 20 at a time | 350 | same | 26 ms | **339 ms** | 816 ms | **exceeded** |

**Flagged for review.** At 20 purchases from different children in flight at once, p95 is above the 300 ms target. At 5 at a time it is 38 ms, so the tail grows with cross-child concurrency, not with load on a single child.

Probable cause (not isolated by a test): every purchase credits the one `system:card_settlement` account, so concurrent purchases from different children conflict on that single document and their transactions retry. The test client, Node, and the in-memory MongoDB also share one machine, which adds queueing. If this holds on realistic infrastructure, the fix is to shard the settlement account (for example by child id hash) while keeping reconciliation per shard. That changes the data model and needs a decision before release. A representative load test against the target infrastructure should be run before relying on the 300 ms figure.

## Not run (needs people, devices or a production window)

| Item | Task | Status |
|---|---|---|
| SC-001: figures update ≤ 5 s on phone and watch, with the phone app in the foreground and in the background | T246 | Not run: needs a paired iPhone and Apple Watch |
| SC-002: request sent from the watch in < 15 s with the phone's Bluetooth off | T246 | Not run: same |
| SC-007, SC-008 timings | T246 | Not run: need a device |
| Midnight complication reset (FR-091) | T246 | Not run: needs a device |
| Revocation on phone logout reaches the watch | T246 | Not run: needs a device. Server side is covered by e2e (session revoked, tokens deleted, watch token dies at once). |
| SC-010: 10+ children read the complication in ≤ 5 s, ≥ 90% correct | T247 | Not run: needs a usability session with parental consent |
| Production MongoDB replica-set cut-over (quickstart §6) | T248 | Not scheduled: needs an owner, a window, and rollback steps recorded here |
| Fuel wallet migration `--apply` | T240 | Not run against real data. Script and flow are tested end to end on a throwaway replica set. **The Fuel team must confirm legacy balances are in halalas before `--apply`.** |

## Sign-offs still needed before release

- Product/security: the separate watch device session (plan Risk #2).
- Fuel team: legacy balance unit (see above).
- Apple: APNs key for team `TY73VN2JFG`.
- Operations: production `OPS_ALERT_WEBHOOK_URL` target (plan Risk #12), and a decision on the settlement-account contention above.
