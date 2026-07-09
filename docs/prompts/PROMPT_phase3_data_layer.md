# Claude Code prompt — Phase 3: managed data-layer hardening (Supabase)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit in focused steps, and **stop at the STOP marker**. This run hardens DB connectivity/config only — no deployment, no Redis, no app-logic changes.

---

You are working in **PulseDesk** (FastAPI + async SQLAlchemy on Postgres/Supabase). Context: `docs/CLOUD_MIGRATION_RUNBOOK.md`, Phase 3. This run makes the database connection production-safe: pooling that works with Supabase's pooler, enforced SSL, a bounded pool, and a correct migration connection. Local SQLite dev must stay effortless and unchanged.

## The one flaw to avoid (read first)
Supabase's transaction-mode pooler (**Supavisor**, port **6543**) does **not** support prepared statements. asyncpg uses them by default, so an app pointed at the pooler will intermittently fail with `prepared statement "__asyncpg_..." does not exist` / `DuplicatePreparedStatementError`. When connecting through the pooler you **must** disable asyncpg statement caching (`statement_cache_size=0`) and SQLAlchemy's prepared cache (`prepared_statement_cache_size=0`). Migrations (DDL) must use the **direct** connection (port 5432), not the pooler. Getting this wrong is the classic "works in dev, flakes in prod" failure — prevent it.

## Ground rules
- Keep the suite green. Baseline: backend `pytest` 129 passing. Add tests for the config logic; don't weaken existing ones.
- **Local dev unchanged**: default SQLite (`sqlite+aiosqlite:///./clinic_emr.db`) needs zero new env vars and none of the Postgres-only options (SSL, statement-cache tweaks) may be applied to SQLite.
- No business-logic changes. This is connection/engine configuration + ops docs.
- Keep the existing `DATABASE_URL` async-coercion behavior.

## Implement (code)
1. **Refactor `src/database.py`** to build the async engine from env, via a small **unit-testable helper** (e.g. `build_engine_options(database_url, env) -> dict`) so the logic can be tested without a real DB:
   - **Postgres + pooler**: when `DB_POOLED=true` (or the URL host/port indicates Supavisor 6543), pass `connect_args={"statement_cache_size": 0, "ssl": <ssl>}` and `execution_options`/engine kwarg `prepared_statement_cache_size=0`. Prefer `NullPool` **or** a small bounded pool per the pooler mode — document the choice; with transaction pooling, `NullPool` (let Supavisor pool) is the safe default.
   - **Postgres direct**: bounded SQLAlchemy pool from env — `pool_size` (default 5), `max_overflow` (default 10), `pool_timeout` (default 30), keep `pool_pre_ping=True`, `pool_recycle` (default 300).
   - **SSL**: for Postgres, enable SSL by default in production (`DB_SSL` env, default require in prod). Build an asyncpg-compatible `ssl` connect arg. Never apply to SQLite.
   - **SQLite**: unchanged (no pool/SSL/statement args).
2. **Migration connection**: make Alembic use a **direct** URL. Add `DIRECT_DATABASE_URL` (falls back to `DATABASE_URL` when unset, so dev is unaffected) and use it in `alembic/env.py`. Do not point migrations at the pooler.
3. **Config docs + fail-fast**: add `DB_POOLED`, `DB_SSL`, `DIRECT_DATABASE_URL`, and the pool-size vars to the env table. Extend the production fail-fast check only where it prevents a real footgun (e.g. warn/fail if `ENV=production` and SSL is explicitly disabled). Don't over-constrain.
4. **Docs**: update `docs/CLOUD_MIGRATION_RUNBOOK.md` Phase 3 to mark connectivity done and record the pooler/SSL decisions and the two-URL (pooled app / direct migrations) setup.

## Operational checklist (NOT code — document in the runbook, do not attempt here)
These are Supabase-dashboard / infra actions; list them clearly as human steps so nothing is silently assumed done:
- Enable automated daily backups **and Point-In-Time Recovery**; **rehearse a restore** into a scratch project (an untested backup is not a backup).
- Separate **staging** and **production** databases/projects; never run an unproven migration against prod first.
- Create a **least-privilege** application DB role scoped to the schema (not the Supabase superuser) for the app's `DATABASE_URL`; keep the superuser only for migrations if required.
- Record connection strings: app → pooler (6543, `?pgbouncer=true`-style), migrations → direct (5432).

## Tests (add these)
- `build_engine_options`: SQLite URL → no pool/SSL/statement args; Postgres direct → bounded pool kwargs; Postgres pooled (`DB_POOLED=true`) → `statement_cache_size=0` + `prepared_statement_cache_size=0` + NullPool; SSL applied for Postgres in prod, absent for SQLite.
- Alembic URL selection: `DIRECT_DATABASE_URL` used when set, else falls back to `DATABASE_URL`.
- Existing DB-backed tests (SQLite) still pass unchanged — prove the SQLite path took none of the Postgres options.

## Acceptance criteria
- All 129 existing tests pass plus the new config tests; SQLite dev flow byte-for-byte unchanged (no new required env vars locally).
- Engine, when pooled, disables prepared statements (both asyncpg and SQLAlchemy) — the Supavisor footgun is provably prevented.
- SSL enforced for Postgres in production; migrations use the direct URL.
- The runbook clearly separates the code changes from the human ops checklist (backups/PITR/restore drill/least-privilege).
- Focused commits (e.g. `refactor(db): env-driven engine options`, `feat(db): pooler-safe + SSL config`, `feat(alembic): direct migration URL`, `test(db): engine option matrix`, `docs: Phase 3`).

## STOP
After commits are green, **stop and summarize**: files changed, new env vars, the pooled-vs-direct decision, how SQLite stays untouched, the human ops checklist still to do, and test counts. Do **not** start Phase 4 (deploy) — that is the next reviewed run, and it also depends on the SMS provider (done) and this phase.
