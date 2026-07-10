# Claude Code prompt — Kill the UUID-string bind bug at the root (systemic sweep)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained, backend-only. Keep the suite green, commit focused, **stop at the STOP marker**.

---

You are eliminating a **recurring crash class** in **PulseDesk**, not another single instance of it. Several times now the same bug has been fixed reactively — `vitals.py`, `visits.py`, then four `prescriptions.py` read endpoints: a router filters a `postgresql.UUID(as_uuid=True)` column using a **raw string** from `token.get("clinic_id")` / `token.get("sub")` (or a str-returning `_get_context`), which crashes SQLite's UUID bind processor (and is fragile on asyncpg). It keeps reappearing wherever a code path had no test. Fix it **systemically** so it can't recur.

## Approach (do a real root-cause pass, then guard it)
1. **Audit every router** in `src/routers/` (including `admin/`) for the pattern: a value taken from the JWT (`token.get("clinic_id")`, `token.get("sub")`, or a helper returning them as `str`) that is then used in a SQLAlchemy filter/`==` against a UUID column, or passed as a UUID FK value. List every occurrence.
2. **Coerce consistently.** Introduce one shared helper (e.g. in `security.py` or a small `context.py`) — `as_uuid(value) -> UUID | None` — and make **all** the per-router `_get_context`/clinic/patient extractors return real `UUID`s (mirroring the already-fixed `appointments.py`/`ambulance.py`/`records.py`). Replace ad-hoc `UUID(str(...))` sprinkles with the shared helper so there's one canonical coercion. Do not change auth/tenant logic — only the type of the id used in queries.
3. **Consider the deeper fix, then decide.** Evaluate replacing the raw string comparisons' risk at the type layer — e.g. a `TypeDecorator`/SQLAlchemy 2.0 `Uuid` that accepts `str` on bind — as an alternative that would make the whole class impossible. If it's low-risk and migration-free (type change only, same storage), prefer it; if it needs a migration or risks the `postgresql.UUID` behavior on Postgres, **don't** — stick with the coercion sweep and note why. Document the decision.
4. **Add a guardrail test per affected router**: hit each previously-untested list/get path (as a staff token *and*, where relevant, a patient token) and assert `200` — proving the str→UUID bind no longer crashes. Prioritize the endpoints that currently have **no** test coverage (that's where the bug hides).

## Ground rules
- Backend-only; no schema migration unless the type-level fix is chosen and proven migration-free.
- Preserve multi-tenant isolation and every existing behavior; this is a correctness/robustness pass.
- Keep the suite green (backend currently ~192); every new test must pass. Update the README count.

## Acceptance criteria
- No router passes a raw JWT string into a UUID-column filter/value; all use the shared coercion (or the type-level fix).
- Every previously-uncovered list/get endpoint that had the pattern now has a smoke test asserting it doesn't crash.
- The audit is documented (which occurrences existed, what changed, and the type-fix decision + rationale).
- All suites green; README updated.
- Focused commits (e.g. `fix(api): coerce JWT ids to UUID across all routers (systemic)`, `test(api): smoke-cover previously-untested list/get endpoints`, `docs: UUID-bind audit + decision`).

## STOP
After green, **stop and summarize**: the full list of occurrences found + fixed, whether you took the coercion sweep or the type-level fix (and why), the endpoints newly smoke-tested, and the test count. Note the remaining code item is **admin_app** (run `docs/prompts/PROMPT_admin_app_services_and_session.md`); everything after that is the human-only ops checklist in `docs/MARKET_READINESS.md`.
