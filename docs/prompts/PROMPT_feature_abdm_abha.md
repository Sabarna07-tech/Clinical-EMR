# Claude Code prompt — Feature 5: ABDM / ABHA real integration

> Paste below the line into Claude Code with the `clinic_emr` repo open. Self-contained, gated, commit per step. **Stop at the STOP marker.** This is the heaviest feature and is **gated on external NHA approvals** — build against the ABDM **sandbox**, keep everything behind a feature flag, and clearly separate the human registration steps.

---

You are replacing PulseDesk's **mock ABDM** with a real (sandbox-first) integration so the clinic can create/verify **ABHA** IDs, publish **FHIR R4** health records to the national network, and honor **consent** — India's increasingly-mandated interoperability layer.

## Context & honest scoping
- Today: `Patient.abha_id` exists and `/abha/link` is **mocked** (no gateway). ABDM is an external system: it requires **NHA sandbox credentials**, and for production a registered **HFR** (facility) + **HPR** (practitioner) ID and go-live approval — **human steps, not code** (document them; do not block the build on them).
- Build against the **sandbox gateway** behind an abstraction + feature flag (`ABDM_ENABLED`, `ABDM_ENV=sandbox|prod`), exactly like the pluggable sender/storage patterns. All gateway calls go through one `AbdmClient` so tests can inject a fake — **no live calls in tests**.
- FHIR R4 is the record format. Consent is mandatory before sharing.

## Implement
1. **`AbdmClient`** (`src/abdm.py`): typed async client (httpx) for the sandbox — session/token acquisition, ABHA create (via Aadhaar/mobile OTP) + verify, care-context linking, and the HIP callbacks. `MockAbdmClient` for dev/test. Config-driven creds; fail-fast in prod when `ABDM_ENABLED` and creds/HFR/HPR missing.
2. **ABHA enrolment/verification API** (`/v1/abdm`): create/verify ABHA at registration (mobile/Aadhaar OTP flow → store verified `abha_id` + `abha_address` on the patient); replace the mocked `/abha/link`. Real OTP round-trips go through `AbdmClient`.
3. **FHIR R4 record generation**: a `src/fhir.py` that maps PulseDesk data → FHIR R4 bundles — OPD **Composition** (visit/consultation note), **MedicationRequest** (prescription), **DiagnosticReport**/**Observation** (lab/vitals), **DocumentReference** (uploaded reports). Unit-test the mapping (this is the highest-value, fully-testable part — no gateway needed).
4. **Consent + care-context**: record explicit consent (extend the existing `ConsentLog`) before any data share; link care contexts to the ABHA; implement the **HIP** flow to serve records on a consented request. (HIU / pulling others' records is optional/phase-2 — note it.)
5. **Data model**: add what's needed (`abha_address`, consent artefact refs, care-context link table) via migration; keep everything nullable/flagged so non-ABDM clinics are unaffected.
6. **Audit/PHI**: every ABDM data share writes an audit row; no PHI/tokens in logs; consent enforced server-side.

## Tests (all with `MockAbdmClient` / no network)
- FHIR mapping: a visit+prescription+report → a valid FHIR R4 bundle with the expected resource types and references (assert structure, not a live post).
- ABHA create/verify flow via the fake gateway; verified `abha_id`/`abha_address` persisted; failure surfaces cleanly.
- Consent gate: serving a record **without** a recorded consent is refused; **with** consent it's allowed and audited.
- Feature flag off (default) → endpoints inert / not required; prod + `ABDM_ENABLED` missing creds → fail fast.

## Human prerequisites (document in `docs/ABDM.md`, do NOT attempt)
- Register for the **NHA/ABDM sandbox**; obtain client credentials.
- Obtain **HFR** (Health Facility Registry) ID and **HPR** (practitioner) IDs.
- Complete the **milestone/go-live** certification before switching `ABDM_ENV=prod`.

## Acceptance criteria
- ABHA create/verify + FHIR R4 bundle generation + consent-gated HIP sharing work against the **sandbox/fake**, behind a feature flag, with the mock replaced.
- Non-ABDM clinics fully unaffected (flag off = no behavior change); no live calls in tests; suite green; migration clean.
- `docs/ABDM.md` documents the human registration path and the flag/env model.
- Focused commits (`feat(abdm): AbdmClient + config/flag`, `feat(abdm): ABHA enrolment/verify`, `feat(fhir): R4 bundle mapping`, `feat(abdm): consent-gated HIP care-context`, `test`, `docs(abdm)`).

## STOP
Summarize: what's real vs sandbox-only, the FHIR resources mapped, the consent model, the feature-flag/env design, the human prerequisites still outstanding, and the test count. This completes the India feature-gap roadmap (`docs/FEATURE_ROADMAP.md`).
