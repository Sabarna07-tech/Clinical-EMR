# Claude Code prompt — Repo hygiene + understandability pass

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained, low-risk (no app-logic changes). Work the tasks in order, keep all suites green, commit per task, **stop at the STOP marker**. Verify before deleting.

---

You are cleaning up the **PulseDesk** monorepo to make it clean and understandable, without changing any behavior. Nothing here should alter app logic or tests' meaning. After each task, confirm backend `pytest`, the Flutter app/package suites, and `flutter analyze` are still green.

## Task 1 — Purge committed dev-scratch scripts
`backend/api/` contains one-off scratch scripts that are not part of the app: `patch_*.py` (e.g. `patch_auth.py`, `patch_tests.py`…`patch_tests8.py`, `patch_models.py`, `patch_reports.py`, etc.), `drop_tables.py`, `fix_migration.py`, `sync_db.py`.
- **Verify they're unused**: grep the repo to confirm nothing in `src/`, `tests/`, `alembic/`, CI, or docs imports/invokes them. (They're already excluded from the Docker image via `.dockerignore`.)
- `git rm` all confirmed-scratch scripts. If any one is genuinely still needed, keep it but move it to a clearly-labelled `backend/api/scripts/` with a one-line header comment on what it does — don't leave ambiguous `patch_*` files at the package root.
- Commit: `chore(backend): remove one-off dev-scratch scripts`.

## Task 2 — Stop tracking build artifacts and databases
- **Databases:** `git rm --cached` every tracked `*.db` (e.g. `backend/api/clinic.db`, `clinic_emr.db`, `*_test*.db`). Keep local files; just untrack. These must never be in git (bloat + potential data leakage).
- **Build output:** `git rm -r --cached` every tracked `build/` directory (`apps/*/build/`, `packages/*/build/`). Flutter build output is machine-specific and must not be tracked.
- **`.gitignore` audit:** ensure a single coherent ignore set covers `*.db`, `**/build/`, `.dart_tool/`, `__pycache__/`, `*.pyc`, `.venv/`, `.DS_Store`, and backend `.env` (keep `.env.example` tracked). Consolidate root vs nested `.gitignore` so the rules are obvious.
- Confirm `git status` is clean of build/db noise afterward; the apps still build/test locally (untracking doesn't delete local files).
- Commit: `chore: untrack build artifacts + databases; tighten .gitignore`.

## Task 3 — Organize `docs/` and root
- Create `docs/prompts/` and move all `docs/PROMPT_*.md` and the root `AMBULANCE_MASTER_PROMPT.md` into it (these are process/workflow artifacts, not product docs). Add a one-paragraph `docs/prompts/README.md` explaining they're an archive of task prompts used during the build-out.
- Keep genuine docs at `docs/` root: `CLOUD_MIGRATION_RUNBOOK.md`, `DEPLOY_flyio.md`, `IMPLEMENTATION_STATUS.md`, and the new architecture doc (Task 4).
- Commit: `docs: archive task prompts under docs/prompts/`.

## Task 4 — Add an architecture/onboarding doc + tidy READMEs
- Write `docs/ARCHITECTURE.md`: a concise map a new engineer can read in 10 minutes —
  - monorepo layout (the 3 Flutter apps, `backend/api`, `backend/ai-service`, `packages/{domain,local_cache,ui_widgets,api_client}`),
  - the request/auth flow (OTP → JWT access+refresh, 15-min access token, silent refresh via `packages/api_client`, multi-tenant `clinic_id` isolation),
  - data & storage (Alembic migrations, pooler-vs-direct URLs, report object storage),
  - realtime (telehealth + ambulance WebSockets, single-instance constraint),
  - where each domain lives (routers ↔ models ↔ schemas), and how to run tests.
  Keep it prose + a couple of small diagrams/tables; link out to the runbook and IMPLEMENTATION_STATUS rather than duplicating.
- **Tidy `README.md`**: ensure the test counts and feature list are current, and add a short "Architecture" section linking to `docs/ARCHITECTURE.md`. Don't bloat it.
- Add minimal `README.md` stubs where a package/app lacks one (one paragraph: purpose + how to test), especially `packages/api_client`.
- Commit: `docs: add ARCHITECTURE.md + refresh READMEs`.

## Task 5 — Verify nothing broke
- Run backend `pytest`, all Flutter app + package suites, and `flutter analyze` everywhere; confirm the same green counts as before this run (no test meaning changed).
- Confirm the Docker image still builds (or, if Docker isn't available, that `.dockerignore`/Dockerfile still reference only existing paths).
- Summarize the before/after tree tidiness.

## Ground rules
- **No app-logic or test-behavior changes.** This is deletion/untracking/moving/docs only.
- Verify-before-delete; if unsure whether a file is scratch, move it to `scripts/` with a note instead of deleting.
- Focused commits as listed; working tree clean at the end.

## STOP
After green, **stop and summarize**: what was removed vs untracked vs moved, the final `.gitignore` coverage, the new docs added, and confirmation that all suites are unchanged-green. Note the next functional run is **admin_app** (extract service layer from its 13 screens → adopt `packages/api_client` → add tests).
