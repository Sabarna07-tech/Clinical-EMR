# Claude Code prompt — Phase 2a: reports → pluggable object storage

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit in focused steps, and **stop at the STOP marker**. Do not do Redis, WebSocket fan-out, or deployment in this run — those are later Phase 2/5 increments.

---

You are working in **PulseDesk** (FastAPI + async SQLAlchemy backend, three Flutter apps). Context: `docs/CLOUD_MIGRATION_RUNBOOK.md`, Phase 2. This run does **one thing**: move lab-report file storage off local disk behind a pluggable backend so files survive redeploys on a container PaaS. Everything else stays unchanged.

## Why
`backend/api/src/routers/reports.py` writes uploads to local disk (`UPLOAD_DIR = .../uploads/reports/`, `stored_path.write_bytes(content)`) and serves them via `FileResponse(path=report.file_path, ...)`. On a PaaS the container filesystem is ephemeral, so **every redeploy deletes all uploaded reports**. Fix by introducing a storage abstraction with a local backend (unchanged dev behavior) and a Supabase Storage / S3-compatible backend for prod.

## Ground rules
- Keep the suite green. Baseline: backend `pytest` 110 passing, Flutter analyze/test green. Add new tests; don't weaken existing ones.
- Local dev behavior must be **identical** by default (`STORAGE_BACKEND=local`). No new required env vars for local dev.
- PHI safety: downloads must stay behind the existing auth + clinic-isolation checks. Do not log signed URLs or file contents. Keep phone/PII masking intact.
- Mirror existing patterns (router style, config via env, tests via `TestClient` + SQLite). Do not add heavy dependencies beyond an S3/Supabase client already implied by `requirements.txt` (`supabase` is already a dependency).

## Implement
1. **Storage abstraction** — new module `src/storage.py`:
   - A `StorageBackend` protocol/ABC with: `save(key: str, content: bytes, content_type: str | None) -> str` (returns an opaque stored-ref), `load(ref: str) -> bytes` **or** `open_stream(ref)`, `delete(ref) -> None`, and optionally `signed_url(ref, ttl) -> str`.
   - `LocalStorage` — current behavior, rooted at the existing `uploads/reports/` dir; ref is the local path (keep back-compat with rows already stored).
   - `SupabaseStorage` (or generic S3 via the existing `supabase` client / boto3-style) — stores under a bucket + key; ref encodes the object key.
   - A factory `get_storage()` selecting by `STORAGE_BACKEND` env (`local` default, `supabase`/`s3` in prod), reading bucket/credentials from env.
   - Distinguish backends when reading old vs new refs: either scheme-prefix the ref (e.g. `local:/abs/path` vs `supabase:bucket/key`) **or** add a nullable `storage_backend` column via a small Alembic migration. Prefer the migration-light scheme-prefix, but keep existing `file_path` rows readable (treat a bare path as `local`).
2. **Wire `reports.py`** to the abstraction:
   - `upload_report` → `get_storage().save(...)`; store the returned ref in `file_path` (and keep `file_name`, `mime_type`, `file_size`).
   - `download_report` → stream from the backend behind the existing auth check (use `StreamingResponse` for object storage; keep `FileResponse` for local). If you expose signed URLs instead, they must be short-TTL and only returned to an authorized caller — default to streaming-through-app for PHI safety.
   - `delete_report` → `get_storage().delete(ref)` (best-effort; still soft-delete the row as today).
3. **Config**: add `STORAGE_BACKEND`, `STORAGE_BUCKET`, and credential vars to the env documentation and the production fail-fast check (from Phase 1) — required only when `STORAGE_BACKEND != local`. Local dev needs none.
4. **Docs**: update `docs/CLOUD_MIGRATION_RUNBOOK.md` Phase 2 to mark object storage done, and add the new env vars to the README/runbook env table.

## Tests (add these)
- Round-trip against `LocalStorage`: upload → row has a ref → download returns the same bytes → delete removes it. (Extends existing report tests.)
- A **fake in-memory backend** injected via the factory/override to exercise the object-storage path without network: upload → download streams identical bytes → delete. Assert downloads still enforce clinic isolation / ownership (a caller from another clinic gets 404/403).
- Back-compat: a report row whose `file_path` is a bare local path (old format) still downloads via the local backend.
- Config: `STORAGE_BACKEND=supabase` with missing bucket/creds under `ENV=production` fails fast at startup.

## Acceptance criteria
- Default (`local`) behavior byte-for-byte unchanged; all 110 existing tests still pass, plus the new storage tests.
- No report bytes touch the container's ephemeral disk when `STORAGE_BACKEND=supabase`.
- Downloads remain authenticated and clinic-isolated; no signed URLs or file contents in logs.
- `flutter analyze`/tests unaffected (no client changes needed; the download endpoint contract is preserved).
- Focused commits (e.g. `feat(storage): pluggable StorageBackend`, `refactor(reports): use storage abstraction`, `test(storage): local + fake-object backends`, `docs: Phase 2 object storage`).

## STOP
After commits are green, **stop and summarize**: files changed, new env vars, the storage backends implemented, how old rows stay readable, and test counts. Do **not** start Redis / rate-limit / WebSocket fan-out (Phase 2b/5) — that is the next reviewed run.
