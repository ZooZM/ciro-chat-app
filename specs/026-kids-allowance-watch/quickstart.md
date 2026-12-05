# Quickstart: Kids Allowance with Apple Watch Companion (026)

How to run and check each phase on its own. Phase 1 needs only the backend. Phase 2 adds the Flutter app. Phase 3 adds the watch.

Repos (siblings):
- `ciro-chat-app/`: this repo (Flutter, Spec Kit, `ios/Runner.xcodeproj`)
- `chat-app-backend/`: NestJS backend (remote `ciro-app-backend-local`), branch `026-kids-allowance-watch`

---

## 0. Prerequisites

- Node 22+, Docker Desktop, Xcode 26.x (watchOS SDK), Flutter 3.41.x
- A paired iPhone + Apple Watch (watchOS 10+) for Phase 3 device tests. Simulators work for everything except WatchConnectivity pairing edge cases and APNs.

## 1. Backend: Mongo replica set + env

### 1.1 Local docker (single-node replica set, research R2)

`docker-compose.local.yml` after this feature:

```yaml
  mongo-keyfile:              # one-shot: generates the keyfile auth+replSet requires
    image: mongo:8
    entrypoint: ["bash", "-c", "test -f /keyfile/key || (openssl rand -base64 756 > /keyfile/key && chmod 400 /keyfile/key && chown 999:999 /keyfile/key)"]
    volumes: [mongo_keyfile:/keyfile]

  mongodb:
    image: mongo:8
    command: ["mongod", "--replSet", "rs0", "--keyFile", "/keyfile/key", "--bind_ip_all"]
    depends_on: { mongo-keyfile: { condition: service_completed_successfully } }
    volumes: [mongodb_data:/data/db, mongo_keyfile:/keyfile]
    # healthcheck: same mongosh ping as today

  mongo-init-replica:         # one-shot, safe to re-run
    image: mongo:8
    depends_on: { mongodb: { condition: service_healthy } }
    entrypoint: ["mongosh", "--host", "mongodb", "-u", "${MONGO_ROOT_USERNAME}", "-p", "${MONGO_ROOT_PASSWORD}",
                 "--authenticationDatabase", "admin", "--quiet", "--eval",
                 "try { rs.status() } catch (e) { rs.initiate({_id:'rs0',members:[{_id:0,host:'mongodb:27017'}]}) }"]
```

App `MONGODB_URI`: `mongodb://…@mongodb:27017/chatapp?authSource=admin&replicaSet=rs0`. From the host (Compass, scripts): add `&directConnection=true` and use `localhost:27017`.

```bash
cd ../chat-app-backend
npm run docker:local:down && npm run docker:local:up
docker compose -f docker-compose.local.yml logs app | grep -E "LEDGER|Nest application successfully started"
# Must NOT print "[LEDGER DISABLED]"
```

### 1.2 New env vars (`.env.example` + Joi in `app.module.ts`)

```dotenv
# Kids allowance (026)
ISSUER_PROVIDER=stub                       # stub | (nymcard in a later feature)
ALLOWANCE_MAX_AMOUNT_HALALAS=1000000       # 10,000.00 SAR per amount field
ALLOWANCE_MAX_REQUEST_HALALAS=50000        # 500.00 SAR per child request
ADMIN_API_KEY=<random>                     # existing; also guards /dev/* (non-prod) and /admin/ledger/*

# Watch background push via APNs (optional locally; push disabled with a warning if unset)
APNS_KEY_ID=
APNS_TEAM_ID=TY73VN2JFG
APNS_PRIVATE_KEY=                          # contents of AuthKey_XXXX.p8 (\n-escaped)
APNS_WATCH_TOPIC=com.cirochat.zooz.chinaparts.watchkitapp
APNS_ENV=sandbox                           # sandbox | production
OPS_ALERT_WEBHOOK_URL=                      # optional: ops alerts (ledger mismatch, payout failure) are POSTed here
```

### 1.3 Tests

```bash
npm test                         # unit: decide-authorization, allowance-math, riyadh-time, ledger service,
                                 #       payout idempotency, ownership checks (FamilyAccessService), token sessions
npm run test:e2e -- allowance    # MongoMemoryReplSet + live Redis at REDIS_URL (docker redis or CI service)
npm run test:e2e -- allowance-load   # SC-004: 1,000 purchases incl. 100 concurrent pairs; asserts no limit/balance breach
```

Baseline on `main` before this feature: 3 suites / 10 tests already fail (`ciro-fuel/cars/cars.controller.spec.ts` and the two Fuel wallet specs; research F7). The Fuel wallet specs are deleted with that module. `cars.controller.spec.ts` stays failing and is out of scope.

## 2. Phase 1 check: backend core + stub purchases (curl)

Two test users, P (parent) and C (child), signed in through the normal OTP flow (`POST /auth/send-otp`, `POST /auth/verify-otp`). Export `$P_TOKEN`, `$C_TOKEN`, `$ADMIN`, `$API`.

```bash
H='-H Content-Type:application/json'
# Link (US1)
CODE=$(curl -s -X POST $API/family/link-codes -H "Authorization: Bearer $P_TOKEN" | jq -r .data.code)
curl -s -X POST $API/family/link-codes/preview $H -H "Authorization: Bearer $C_TOKEN" -d "{\"code\":\"$CODE\"}"
curl -s -X POST $API/family/link-codes/claim   $H -H "Authorization: Bearer $C_TOKEN" -d "{\"code\":\"$CODE\"}"
CHILD=$(curl -s -X POST $API/family/link-codes/current/confirm -H "Authorization: Bearer $P_TOKEN" | jq -r .data.child.childId)

# Settings (US1-4): 300.00 monthly on the 15th, 50.00 daily, 30.00 per purchase, gaming blocked
curl -s -X PUT $API/allowance/children/$CHILD/settings $H -H "Authorization: Bearer $P_TOKEN" \
  -d '{"monthlyAmountHalalas":30000,"payoutDay":15,"dailyLimitHalalas":5000,"perPurchaseMaxHalalas":3000,"blockedCategories":["gaming"],"purchaseNotifications":true}'

# Fund the parent (simulated, FR-061), then top up the child 200.00 (US6-1)
curl -s -X POST $API/dev/wallet/simulate/top-up $H -H "Authorization: Bearer $P_TOKEN" -H "x-admin-key: $ADMIN" \
  -H "Idempotency-Key: $(uuidgen)" -d '{"amountHalalas":100000}'
curl -s -X POST $API/allowance/children/$CHILD/top-ups $H -H "Authorization: Bearer $P_TOKEN" \
  -H "Idempotency-Key: $(uuidgen)" -d '{"amountHalalas":20000}'

# US2-1: 25.00 approved → balance 175.00, available today 25.00
curl -s -X POST $API/dev/cards/simulate/purchase $H -H "Authorization: Bearer $C_TOKEN" -H "x-admin-key: $ADMIN" \
  -d '{"merchantName":"School canteen","category":"food_dining","amountHalalas":2500}' | jq .data
# US2-2: 30.00 → declined OVER_DAILY_LIMIT ; US2-5: gaming → BLOCKED_CATEGORY ; gambling → BLOCKED_CATEGORY
# US2-7: concurrency (two 30.00 at once with 40.00 available after a fresh day/limit) → exactly one approved
for i in 1 2; do curl -s -X POST $API/dev/cards/simulate/purchase $H -H "Authorization: Bearer $C_TOKEN" \
  -H "x-admin-key: $ADMIN" -d '{"merchantName":"Kiosk","category":"food_dining","amountHalalas":3000}' & done; wait

# US5: child asks for 50.00, parent approves 20.00 with a note
REQ=$(curl -s -X POST $API/allowance-requests $H -H "Authorization: Bearer $C_TOKEN" \
  -d '{"amountHalalas":5000,"reason":"food","source":"phone"}' | jq -r .data.id)
curl -s -X POST $API/allowance-requests/$REQ/approve $H -H "Authorization: Bearer $P_TOKEN" \
  -d '{"amountHalalas":2000,"note":"Use it for lunch"}' | jq .data.summary.effectiveDailyLimitHalalas   # 7000

# US3: run payouts "as of" the 15th 06:00 Riyadh
curl -s -X POST $API/dev/allowance/jobs/payouts/run $H -H "Authorization: Bearer $P_TOKEN" -H "x-admin-key: $ADMIN" \
  -d '{"asOf":"2026-12-15T03:00:00.000Z"}'
# Run it again → processed: 0 (idempotent per child+month, FR-034)

# FR-022: reconciliation must report status "ok"
curl -s -X POST $API/dev/wallet/reconciliation/run -H "Authorization: Bearer $P_TOKEN" -H "x-admin-key: $ADMIN"
curl -s "$API/admin/ledger/reconciliation?limit=1" -H "x-admin-key: $ADMIN" | jq '.data.items[0].status'
```

Security checks (must all fail):
- A third user calls `GET /allowance/children/$CHILD/summary` → `404 CHILD_NOT_FOUND`.
- C calls `PUT /allowance/children/$CHILD/settings` → `404`.
- Any `/dev/*` route without `x-admin-key` → `401`.
- With `NODE_ENV=production`, `/dev/*` → `404`.

Socket check: connect with `socket.io-client` as P and as C (`auth: { token }`) and watch for `allowanceUpdated` within 5 s of each purchase (SC-001).

## 3. Phase 2 check: Flutter parent + child

```bash
cd ../ciro-chat-app
flutter pub get   # adds local_auth
dart run build_runner build --delete-conflicting-outputs
flutter test test/features/family_allowance test/core/services/watch_session_service_test.dart
flutter analyze   # warnings are errors (constitution VI)

# Staging/dev build with the hidden simulator screen (FR-060); never pass these for production
flutter run --dart-define=ENABLE_DEV_TOOLS=true --dart-define=DEV_ADMIN_API_KEY=$ADMIN
```

Manual script (two devices or one device + one simulator):
1. Parent: Wallet → balance card shows the **real** wallet balance (FR-026) → "My children" → **Add child** → QR with countdown.
2. Child: Wallet tab → "Link to a parent" → scan → sees the parent's name → Confirm. Parent sees the child's name and phone → Confirm (FR-002/003, SC-007 < 2 min).
3. Parent: child settings → set all fields → biometric prompt → save (FR-014, SC-008 < 3 min). The child app shows the new limits read-only within 5 s.
4. Hidden simulator (tap the wallet header 7× on a dev build): top up the parent, then submit a purchase, 2 simultaneous purchases, and a refund. Check that both apps update within 5 s and declined rows show reasons (SC-009).
5. Airplane mode on the child phone → the allowance home still shows figures with "Updated …" (FR-074). Request more → clear "no connection" error, not queued.
6. Log out on the child phone → the watch shows "Open Ciro on your iPhone" (Phase 3).

## 4. Phase 3 check: watch against the real backend

1. Copy the starter (`../CiroWatch` → `ios/CiroWatch/`) and create the targets as described in the starter README / plan Phase 3: "CiroWatch Watch App" (`com.cirochat.zooz.chinaparts.watchkitapp`, watchOS 10.0) + "CiroComplication" (embedded); App Group `group.com.cirochat.zooz.chinaparts.watch` on both; Push Notifications capability on the watch app.
2. Build check:

   ```bash
   xcodebuild -workspace ios/Runner.xcworkspace -scheme "CiroWatch Watch App" \
     -destination 'generic/platform=watchOS Simulator' build
   flutter build ios --no-codesign   # Runner must still build with the embedded watch app
   ```

3. Run the phone app from Flutter as usual, and the watch scheme from Xcode on the paired watch (`flutter run` may not pick the watch destination; research R19).
4. Sign in as the linked child on the phone. Within a few seconds the watch leaves the "Open Ciro on your iPhone" state (token handoff, contracts/watch-connectivity.md §2).
5. Turn off Bluetooth on the phone (the watch stays on Wi-Fi). From the watch: preset 20 → reason Food → Send (SC-002 < 15 s). Approve from the parent device. The watch figures update within 5 s while open (background APNs push; SC-001). Repeat a purchase with the child's phone app in the background (socket off) and record both timings (plan Risk #11).
6. Add the complication. Run a simulated purchase → the complication updates on the next budgeted refresh. At 00:00 Riyadh, the second timeline entry resets "available today" without the network (FR-091).
7. Revocation: log out on the phone → the watch refresh gets `401 Refresh token revoked` → Keychain cleared.

## 5. Ciro Fuel wallet migration (FR-024/025, SC-011)

```bash
cd ../chat-app-backend
npx ts-node -r tsconfig-paths/register src/scripts/migrate-fuel-wallets.ts --dry-run
npx ts-node -r tsconfig-paths/register src/scripts/migrate-fuel-wallets.ts --apply
npx ts-node -r tsconfig-paths/register src/scripts/migrate-fuel-wallets.ts --verify      # must exit 0
npx ts-node -r tsconfig-paths/register src/scripts/migrate-fuel-wallets.ts --retire-legacy  # renames `wallets`
```

Precondition: the Fuel team confirms legacy `balance` is in halalas (research R16).

## 6. Production: standalone → single-node replica set (one-time, research F3/R2)

1. Announce a short maintenance window. Back up: `mongodump --archive=pre-026.gz --gzip`.
2. Deploy the compose change (keyfile service, `--replSet rs0 --keyFile`, init service), with the app scaled to 0.
3. Start `chat-mongo`, run `mongo-init-replica`, and check that `rs.status().ok == 1` and the member host is `chat-mongo:27017`.
4. Update the `MONGODB_URI` secret to add `&replicaSet=rs0`, then start the app. The logs must not contain `[LEDGER DISABLED]`.
5. Rollback: remove the flags and restart. The data files are compatible both ways.
