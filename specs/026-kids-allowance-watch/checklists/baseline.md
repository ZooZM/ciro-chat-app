# Backend Test Baseline (026)

**Recorded**: 2026-11-18 (T002) | **Repo**: `../chat-app-backend` | **Branch**: `026-kids-allowance-watch` (from `bb0bf2e`)

Command: `npx jest` (unit suites, `rootDir: src`).

| | Count |
|---|---|
| Test suites | 44 total: 41 passed, **3 failed** |
| Tests | 307 total: 297 passed, **10 failed** |

Failing suites before any 026 change (matches research F7):

| Suite | Cause | Fate in 026 |
|---|---|---|
| `src/modules/ciro-fuel/cars/cars.controller.spec.ts` | Pre-existing; out of scope | Stays failing; not counted against this feature |
| `src/modules/ciro-fuel/wallets/wallets.controller.spec.ts` | Tests methods that were never written | Deleted with the Fuel wallet module (T241) |
| `src/modules/ciro-fuel/wallets/wallets.service.spec.ts` | Tests methods that were never written | Deleted with the Fuel wallet module (T241) |

Environment notes:
- Node v26.1.0 locally (plan targets Node 22+).
- Redis 7 is running locally at `redis://localhost:6379` (used by the e2e and spend-counter specs).
- Docker Desktop was not running, so `docker-compose.local.yml` could not be brought up during implementation. e2e suites use `MongoMemoryReplSet` (cached binary `mongod-arm64-darwin-8.2.6`).
