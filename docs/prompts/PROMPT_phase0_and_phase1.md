# Claude Code prompt — Verify Phase 0, then implement Phase 1

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. It is self-contained. Work in order, keep the test suite green, and **stop at the STOP marker** for human review before going further. Do not implement Phases 2–6 in this run.

---

You are working in **PulseDesk**, a FastAPI + async SQLAlchemy backend with three Flutter apps. We are moving to the cloud incrementally per `docs/CLOUD_MIGRATION_RUNBOOK.md`. This run covers only **Phase 0 verification/commit** and **Phase 1 (container-clean + config hardening)**. Read `docs/CLOUD_MIGRATION_RUNBOOK.md` first for context.

## Ground rules
- Do not break existing tests. Baseline: backend `pytest` 99 passing (+4 new WebSocket auth tests = 103), `doctor_app` 171, `patient_app` 19, `flutter analyze` clean.
- Mirror existing conventions; do not introduce new styles or dependencies without need.
- Make no behavioral change to business logic. Phase 1 is packaging + config only.
- Commit in small, labelled steps. **Stop at the STOP marker.**

## Part A — Verify & commit the already-applied Phase 0 fixes
The working tree already contains these uncommitted changes (applied in a prior session). Verify them, do not redo them:
- `backend/api/src/audit.py` — `log_audit` is now `async def`.
- `backend/api/src/routers/ambulance.py` — tracking WebSocket now authorizes by clinic + patient ownership and is receive-only; the 4 `log_audit` calls are awaited.
- `backend/api/tests/test_ambulance_api.py` — 4 new `test_track_ws_*` authorization tests.
- `backend/api/.env.example` — restored to placeholder values.
- `.gitattributes` — new, LF normalization.
- `docs/CLOUD_MIGRATION_RUNBOOK.md` — new plan doc.

Steps:
1. If `.git/index.lock` exists and no git process is running, remove it.
2. Confirm `log_audit` is `async` and that all call sites across `src/routers/*.py` use `await log_audit(...)` (billing, clinical_safety, doctors, prescriptions, reminders, reports, ambulance). Fix any stragglers.
3. Run `git add --renormalize .` so the new `.gitattributes` normalizes line endings; confirm the diff is only line-endings where unintended.
4. Run the full suite:
   - Backend: `cd backend/api && DATABASE_URL="sqlite+aiosqlite:///./test.db" pytest -q` — expect all green including the 4 `test_track_ws_*`.
   - `cd apps/patient_app && flutter analyze && flutter test`; `cd apps/doctor_app && flutter analyze && flutter test`; `flutter analyze` for `admin_app` and the three packages.
5. If green, commit as: `fix(security): authorize ambulance tracking WS, make log_audit async, scrub .env.example, normalize line endings`. If anything fails, fix it before proceeding and report what changed.

## Part B — Phase 1: container-clean & config hardening (no new infra)
Implement these, each with a focused commit:

1. **Fix the CORS bug + lock it down.** In `backend/api/src/main.py`, `cors_origins` is parsed from the `CORS_ORIGINS` env var but the `CORSMiddleware` is still hardcoded to `allow_origins=["*"]` with `allow_credentials=True` (invalid + insecure). Change it to use `allow_origins=cors_origins`. Default `CORS_ORIGINS` to the local dev origins already present. Add a backend test asserting that a disallowed `Origin` does not receive `Access-Control-Allow-Origin` and an allowed one does.
2. **Fix the JWT env-name mismatch.** `docker-compose.yml` sets `JWT_SECRET_KEY` and `JWT_ALGORITHM`, but the code reads `JWT_SECRET` (see `src/security.py`). Rename the compose vars to `JWT_SECRET` (drop the unused `JWT_ALGORITHM`) so tokens survive restarts. Grep the repo for any other `JWT_SECRET_KEY` references and reconcile.
3. **Production Dockerfile.** Review `backend/api/Dockerfile` and harden for prod: pinned `python:3.12-slim` base, install deps as a separate cached layer, run as a **non-root** user, no secrets baked in, expose `8000`, start with `uvicorn src.main:app --host 0.0.0.0 --port 8000` (workers via env). Do **not** run migrations in `lifespan`; instead document/add a release command `alembic upgrade head` (e.g. a `release:` step or an entrypoint flag). Keep the image building via `docker compose build`.
4. **Fail-fast config.** Ensure required production env vars are validated at startup when `ENV=production` (at minimum `JWT_SECRET`, `DATABASE_URL`, `CORS_ORIGINS`). `JWT_SECRET` is already enforced in prod in `security.py`; extend the check for the others with a clear error message. Do not weaken dev defaults.
5. **Docs.** Add a short "Running in a container / Phase 1" section to `README.md` (or the runbook) listing the env vars and the `alembic upgrade head` release step. Do not invent deployment steps beyond Phase 1.

## Acceptance criteria (verify before stopping)
- All backend tests green (103+), including the new CORS test; Flutter analyze/test green; no regressions.
- `docker compose build` succeeds; the container runs as non-root; `/health` and `/ready` respond.
- `main.py` no longer uses `allow_origins=["*"]`; CORS is env-driven.
- `docker-compose.yml` uses `JWT_SECRET`; no dangling `JWT_SECRET_KEY` references remain.
- No business-logic/behavioral changes; migrations are not run on app boot.
- Each change is a separate, clearly-messaged commit.

## STOP
After Part B is committed and green, **stop and summarize**: list files changed, new env vars, the container run/release commands, and confirm the test counts. Do **not** begin Phase 2 (object storage / Redis) — that is a separate, reviewed run.
