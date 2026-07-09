# Claude Code prompt — Phase 4: first deployment (Fly.io, single instance)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. This run **produces deploy artifacts + a precise runbook**; it does **not** run the deploy. Commit in focused steps and **stop at the STOP marker**.

---

You are working in **PulseDesk** (FastAPI backend, Phase 0–3 + real SMS done). Context: `docs/CLOUD_MIGRATION_RUNBOOK.md`, Phase 4. Goal: deploy the backend to **Fly.io as a single instance** (Mumbai region), staging first, then production — safely and reversibly. The container is already built for this: `backend/api/Dockerfile` runs non-root on `:8000`, and `docker-entrypoint.sh release` runs `alembic upgrade head` as a gated step.

## Hard boundaries (important)
- **You generate artifacts and a step-by-step runbook. You do NOT deploy.** Do not run `fly launch/deploy/secrets`, do not invent or request credentials, tokens, or account details. The human runs every `fly ...` command on their own account.
- **Single instance only.** In-memory WebSocket rooms (telehealth + ambulance tracking) and the slowapi rate limiter are not multi-instance-safe until Phase 5. Pin exactly one machine and `WEB_CONCURRENCY=1`.
- No app business-logic changes. Keep the 141 tests green.

## Produce
1. **`fly.toml`** (repo-appropriate location; the Docker build context is `backend/api`, so either put it there or set `build` accordingly). Include:
   - `primary_region = "bom"` (Mumbai).
   - Build from the existing `backend/api/Dockerfile`.
   - `[deploy] release_command = "/app/docker-entrypoint.sh release"` — runs migrations against the **direct** DB URL before traffic shifts.
   - `[http_service]` on internal port `8000`, `force_https = true`, `auto_stop_machines = false`, `min_machines_running = 1`, `max_machines_running = 1` (single instance — do not autoscale yet).
   - Health checks: HTTP check on `GET /health` (liveness) and `GET /ready` (readiness/DB ping) with sane intervals/timeouts.
   - Reasonable per-instance concurrency limits.
   - Note in a comment that WebSockets (telehealth signaling, ambulance `/track/.../ws`) require the single-instance pin and Fly's default WS pass-through.
2. **`docs/DEPLOY_flyio.md`** — a precise, copy-pasteable runbook the human follows:
   - Prereqs: install `flyctl`, `fly auth login`, create **two** apps (`pulsedesk-staging`, `pulsedesk-prod`).
   - **Secrets to set** via `fly secrets set` (never commit them) — enumerate every required var with a one-line purpose, grouped: core (`ENV=production`, `JWT_SECRET`, `CORS_ORIGINS`), DB (`DATABASE_URL` → Supabase **pooler 6543**, `DIRECT_DATABASE_URL` → **direct 5432**, `DB_POOLED=true`, `DB_SSL=require`), storage (`STORAGE_BACKEND=supabase`, `STORAGE_BUCKET`, `SUPABASE_URL`, `SUPABASE_KEY`), SMS (`SMS_PROVIDER=msg91`, `MSG91_AUTH_KEY`, `MSG91_SENDER_ID`, `MSG91_TEMPLATE_ID`), payments/AI/obs (`STRIPE_*`, `GEMINI_API_KEY`, `SENTRY_DSN`).
   - The exact deploy sequence: `fly deploy` to **staging** → verify → then `fly deploy` to **prod**. Explain that the `release_command` runs migrations automatically; confirm the release machine can reach the **direct** 5432 endpoint (not the pooler).
   - **Rollback**: `fly releases` + `fly deploy --image <previous>` (or `fly releases rollback`); note that a schema migration may need an explicit Alembic downgrade and to prefer backward-compatible migrations.
   - Point the Flutter apps' `.env` `API_BASE_URL` at the Fly HTTPS URL and rebuild.
3. **`scripts/smoke_test.sh`** (or a small Python script) — a post-deploy smoke test taking a base URL: assert `GET /health` = ok and `GET /ready` = ready; exercise an OTP request end-to-end. For **staging**, document using `DEBUG_OTP_MODE=True` (returns `dev_otp` so you can verify login without a live DLT template) — and a bold warning that `DEBUG_OTP_MODE` must be **unset in production**.
4. **Staging vs prod guidance** in the runbook: staging mirrors prod config (`ENV=production`, real backends) but may temporarily use `DEBUG_OTP_MODE=True` and a test DLT template; production must have DLT approved and `DEBUG_OTP_MODE` unset. Separate Supabase project/bucket for staging.
5. **Docs**: mark Phase 4 in the runbook as "artifacts ready; deploy is a human step," and add a go-live checklist (secrets set, DLT approved, backups/PITR on from Phase 3 ops list, staging smoke passed, rollback rehearsed).

## Validation (do what's possible without deploying)
- If `flyctl` is available, run `fly config validate`; otherwise statically confirm `fly.toml` is well-formed and the release command path matches the entrypoint.
- Confirm the smoke-test script is executable and LF-terminated (per `.gitattributes`).
- Keep `pytest` green (141) — no app code should change; if anything does, justify it.

## Acceptance criteria
- `fly.toml` pins a single Mumbai machine, builds the existing Dockerfile, runs migrations via `release_command`, and health-checks `/health` + `/ready`.
- `docs/DEPLOY_flyio.md` lists every secret, the staging→prod sequence, rollback, and the app repoint — with no secret values committed.
- Smoke-test script verifies health/readiness + OTP path; `DEBUG_OTP_MODE`-in-prod warned against.
- Nothing was actually deployed; no credentials requested or stored.
- Focused commits (e.g. `feat(deploy): fly.toml single-instance Mumbai`, `docs(deploy): Fly.io runbook + go-live checklist`, `feat(deploy): post-deploy smoke test`).

## STOP
After commits are green, **stop and summarize**: artifacts produced, the exact human deploy steps, the full secret list, and the single-instance/WEB_CONCURRENCY constraint. Remind me that scaling past one instance requires Phase 2b (Redis rate limiting) + Phase 5 (Redis WebSocket fan-out) first. Do **not** attempt the deploy.
