# PulseDesk — Monorepo Refactor Guide

**Branch:** `maintenance/monorepo-extract-20260314-0325`  
**Date:** 2026-03-14  
**Author:** Anti-Gravity (automated refactor agent)

---

## What Changed and Why

This refactor transforms the single-project Flutter app into a **monorepo** that prepares for a scalable, cloud-native platform. The doctor-facing mobile app continues to build and run without any functional changes; the restructuring is purely organisational, with stubs added for future services.

---

## New Repository Layout

```
clinic-emr/
├── apps/
│   ├── doctor_app/          # Current Flutter EMR app (moved from root)
│   │   ├── lib/             # All app source (no changes to logic)
│   │   ├── test/            # 160 tests — all pass
│   │   ├── android/         # Android platform project
│   │   ├── assets/          # Images and fixtures
│   │   └── pubspec.yaml     # Now references local packages below
│   └── patient_app/         # Future patient companion app (scaffold only)
│       ├── lib/main.dart    # Placeholder "Coming Soon" screen
│       └── pubspec.yaml
│
├── packages/
│   ├── domain/              # Shared Dart models (clinic_domain)
│   │   ├── lib/
│   │   │   ├── clinic_domain.dart   # Barrel export
│   │   │   └── models/              # 31 model files
│   │   └── pubspec.yaml
│   ├── local_cache/         # SQLite wrapper & migrations (clinic_local_cache)
│   │   ├── lib/
│   │   │   ├── local_cache.dart     # Barrel export
│   │   │   └── database_helper.dart
│   │   ├── migrations/
│   │   │   └── 001_initial_schema.sql
│   │   └── pubspec.yaml
│   └── ui_widgets/          # Shared theme & widgets (clinic_ui_widgets)
│       ├── lib/
│       │   ├── clinic_ui_widgets.dart  # Barrel export
│       │   ├── theme/                  # 7 theme token files
│       │   ├── widgets/                # 7 widget files
│       │   └── utils/                  # 4 utility files
│       └── pubspec.yaml
│
├── backend/
│   ├── api/                 # FastAPI REST backend skeleton
│   │   ├── openapi.yaml     # OpenAPI 3.1 contract (all endpoints)
│   │   ├── src/
│   │   │   ├── main.py      # FastAPI app entry point
│   │   │   └── routers/     # auth, patients, visits, appointments,
│   │   │                    # prescriptions, reports, billing, ai
│   │   ├── requirements.txt
│   │   └── Dockerfile
│   └── ai-service/          # Standalone AI proxy microservice
│       ├── src/
│       │   ├── main.py      # FastAPI app
│       │   └── routes.py    # /v1/ai/interpret-report endpoint
│       ├── requirements.txt
│       └── Dockerfile
│
├── scripts/                 # Placeholder for CI/CD helper scripts
├── infra/                   # Placeholder for Terraform/K8s configs
├── docs/                    # Placeholder for architecture docs
├── repo_backups/            # Pre-refactor backup (see Migration Notes)
│   ├── backup-20260314-0325/  # Full lib/, test/, pubspec copies
│   ├── baseline-analyze.txt
│   ├── baseline-test.txt
│   ├── baseline-build.txt
│   ├── post-refactor-analyze.txt
│   ├── post-refactor-test.txt
│   └── post-refactor-build.txt
└── README.REFACTOR.md       # This file
```

---

## File Moves Summary

| Source (was at root)                               | Destination                             | History preserved?                          |
| -------------------------------------------------- | --------------------------------------- | ------------------------------------------- |
| `lib/`                                             | `apps/doctor_app/lib/`                  | ✅ Yes — git detected 134 renames           |
| `test/`                                            | `apps/doctor_app/test/`                 | ✅ Yes                                      |
| `pubspec.yaml`                                     | `apps/doctor_app/pubspec.yaml`          | ✅ Yes                                      |
| `analysis_options.yaml`                            | `apps/doctor_app/analysis_options.yaml` | ✅ Yes                                      |
| `l10n.yaml`                                        | `apps/doctor_app/l10n.yaml`             | ✅ Yes                                      |
| `lib/models/*.dart`                                | `packages/domain/lib/models/`           | Copied (not moved) — original in doctor_app |
| `lib/services/database_helper.dart`                | `packages/local_cache/lib/`             | Copied — original in doctor_app             |
| `lib/theme/*.dart` + `lib/widgets/` + `lib/utils/` | `packages/ui_widgets/lib/`              | Copied — original in doctor_app             |

> **Note on copies:** Because the doctor app continues to use `package:clinic_emr/...` imports internally (unchanged), the files currently exist in **both** `apps/doctor_app/lib/` and the respective packages. The packages serve as the _target_ state for a future import cleanup pass (see Remaining Work).

---

## How to Run Each App Locally

### Doctor App (current, fully functional)

```bash
cd apps/doctor_app
flutter pub get
flutter run                        # with device/emulator connected
flutter build apk --debug          # debug APK
flutter test                       # 160 tests
```

### Patient App (scaffold only — non-functional)

```bash
cd apps/patient_app
flutter pub get
flutter run    # Shows "Coming Soon" screen
```

### Backend API (stub)

```bash
cd backend/api
pip install -r requirements.txt
# Optional: export GEMINI_API_KEY=your-key
uvicorn src.main:app --reload --port 8000
# Swagger UI: http://localhost:8000/docs
```

### AI Service (stub)

```bash
cd backend/ai-service
pip install -r requirements.txt
export GEMINI_API_KEY=your-gemini-key   # optional; returns stubs without key
uvicorn src.main:app --reload --port 8001
# Health: http://localhost:8001/health
# Swagger: http://localhost:8001/docs
```

### Run Package Tests

```bash
# Domain package (no tests yet — add in next sprint)
cd packages/domain && flutter pub get && flutter test

# local_cache (no tests yet)
cd packages/local_cache && flutter pub get && flutter test

# ui_widgets (no tests yet)
cd packages/ui_widgets && flutter pub get && flutter test
```

---

## Migration Notes

### 1. AI Keys — Security

- **No API keys were found hardcoded** in source files.
- The Gemini key is user-entered at runtime and stored in `SharedPreferences` via `SettingsService`.
- The new `ai_proxy_client.dart` (`useProxy = false` by default) allows routing AI calls through the backend when deployed, keeping keys server-side.
- To enable the proxy: set `AiProxyClient.useProxy = true` and ensure `GEMINI_API_KEY` is set as an environment variable on the backend server.

### 2. Database — Local SQLite

The app continues to use local SQLite via `DatabaseHelper`. No migration required for existing devices.

Future cloud migration path:

1. Add `synced_at DATETIME` columns (migration in `packages/local_cache/migrations/`).
2. Implement a sync service that uploads local records to the backend API (`/v1/patients`, `/v1/visits`, etc.).
3. On first cloud login, run a one-time export: serialize SQLite → JSON → POST to backend.

Schema migration script example (add to `DatabaseHelper._onUpgrade`):

```sql
ALTER TABLE patients ADD COLUMN synced_at TEXT;
ALTER TABLE visits ADD COLUMN synced_at TEXT;
ALTER TABLE invoices ADD COLUMN synced_at TEXT;
```

### 3. Import Paths — Current State

All Dart imports in `apps/doctor_app` still use `package:clinic_emr/...` and work correctly because the files are in place. The packages (`clinic_domain`, `clinic_local_cache`, `clinic_ui_widgets`) are added as `path:` dependencies but are **not yet referenced** by the app code (additive only — no breakage).

**Next step (post-merge):** Run a scoped import replacement pass:

```
package:clinic_emr/models/ → package:clinic_domain/models/
package:clinic_emr/theme/  → package:clinic_ui_widgets/theme/
package:clinic_emr/widgets/ → package:clinic_ui_widgets/widgets/
```

---

## Analyze & Test Results

### Baseline (before refactor)

| Check                       | Result          |
| --------------------------- | --------------- |
| `flutter analyze`           | ✅ No issues    |
| `flutter test`              | ✅ 160/160 pass |
| `flutter build apk --debug` | ✅ Success      |

### Post-refactor (apps/doctor_app)

| Check                       | Result                                              |
| --------------------------- | --------------------------------------------------- |
| `flutter analyze`           | ✅ No errors or warnings (2 info items — see below) |
| `flutter test`              | ✅ 160/160 pass                                     |
| `flutter build apk --debug` | ✅ Success                                          |

#### Remaining info items

| File                                | Line | Rule                      | Description                                                                                   |
| ----------------------------------- | ---- | ------------------------- | --------------------------------------------------------------------------------------------- |
| `lib/services/ai_proxy_client.dart` | 47   | `use_null_aware_elements` | `if (patientAge != null)` inside `jsonEncode({})` — intentional, suppressed with `// ignore:` |
| `lib/services/ai_proxy_client.dart` | 48   | `use_null_aware_elements` | `if (patientGender != null)` — same as above                                                  |

These are stylistic `info` items in new code only; they do not affect functionality.

---

## Remaining Issues & Proposed Next Steps

### Priority 1 — Import Migration (next sprint)

- [ ] Replace `package:clinic_emr/models/` imports with `package:clinic_domain/models/` throughout `apps/doctor_app/lib/`
- [ ] Replace `package:clinic_emr/theme/` and `widgets/` imports with `package:clinic_ui_widgets/`
- [ ] Move `DatabaseHelper` usages to `package:clinic_local_cache/`
- [ ] After migration, add `dart pub publish --dry-run` for each package to verify correctness

### Priority 2 — Backend Implementation

- [ ] Swap SQLite stubs in `backend/api/` with real PostgreSQL (asyncpg + SQLAlchemy async)
- [ ] Add Alembic migrations for the server-side schema
- [ ] Implement JWT authentication with refresh tokens
- [ ] Add role-based access control (doctor, admin, patient)
- [ ] Implement AI response JSON parsing in `backend/api/src/routers/ai.py`

### Priority 3 — CI/CD

- [ ] Add GitHub Actions workflow matrix:
  - `apps/doctor_app`: `flutter analyze`, `flutter test`, `flutter build apk`
  - `packages/domain`, `packages/local_cache`, `packages/ui_widgets`: `flutter test`
  - `backend/api`, `backend/ai-service`: `pytest`, Docker build
- [ ] Add `.github/workflows/monorepo-ci.yml`

### Priority 4 — Patient App

- [ ] Implement patient registration screen
- [ ] Appointment booking (calls `/v1/appointments`)
- [ ] View own lab reports (calls `/v1/reports`)
- [ ] Notification feed

### Priority 5 — Infra

- [ ] Add `infra/terraform/` for GCP Cloud Run / Cloud SQL provisioning
- [ ] Add `infra/k8s/` Helm charts for staging
- [ ] Configure secrets management (GCP Secret Manager / AWS Secrets Manager)

### Priority 6 — Lint Cleanup

- [ ] Fix `use_null_aware_elements` in `ai_proxy_client.dart` once team confirms Dart 3.7+ null-aware element syntax
- [ ] Run `dart fix --apply` on all packages

---

## Revert Patch

If the monorepo restructuring causes unexpected issues, revert with:

```bash
git checkout main
# Or to undo commits selectively:
git revert <sha> --no-edit
```

See `repo_backups/backup-20260314-0325/` for a full copy of the original source tree.
