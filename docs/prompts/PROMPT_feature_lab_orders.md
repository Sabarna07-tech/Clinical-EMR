# Claude Code prompt — Feature 4: Lab / diagnostics ordering workflow

> Paste below the line into Claude Code with the `clinic_emr` repo open. Self-contained, gated, commit per step. **Stop at the STOP marker.**

---

You are adding a **lab/diagnostics ordering workflow** to **PulseDesk**: order tests from the consultation, track sample→result, capture results, and alert the patient — closing the loop that today only supports uploading a finished report.

## Context
`reports` (with pluggable object storage) handles finished report files. `visits`, `PrescriptionOrder`, `invoices`, and a `service_catalog`/`tariff_plans` master exist. Multi-tenant on `clinic_id`; UUID-coercion helper; notify layer (in-app/SMS/WhatsApp) available; migrations chain to `alembic heads`.

## Implement
1. **Models** (new module, shared `Base`): `LabTestCatalog` (clinic-scoped test definitions: name, `loinc_code` optional, specimen, price, `reference_range`/unit, linkable to `service_catalog`), `LabOrder` (`clinic_id`, `patient_id`, `visit_id` nullable, `ordered_by`, `status`: ordered→sample_collected→in_progress→resulted→verified→cancelled, `priority`, notes), `LabOrderItem` (order ↔ test), `LabResult` (per item: value, unit, `flag` normal/high/low/critical, resulted_by, resulted_at, optional link to a `reports` file for the PDF).
2. **API** `/v1/lab` (mount): manage the test catalog; `POST /orders` (from a visit, one or many tests — clinic-isolated, role-gated); list/get orders (paginated, patient sees own); `PATCH /orders/{id}/status` (validated transitions); `POST /orders/{id}/results` enter/attach results per item, compute the normal/high/low/critical `flag` vs reference range; on `resulted`/`verified`, notify the patient ("your lab result is ready") and optionally auto-create an invoice from catalog prices. Reuse the report object-storage path for attached PDFs.
3. **Flutter (primary screens):**
   - doctor_app: "Order tests" from the visit screen (pick from catalog), and a results view.
   - patient_app: lab orders + results with the flag surfaced, on records/home (design-system cards + `AsyncStateView`).
   - admin_app (optional): a lab worklist (orders by status) if low-effort.
   Route via typed services + `sharedAuthHttpClient`.

## Tests
- Order from a visit with N tests → 201; status lifecycle transitions valid/invalid; result entry computes the correct flag vs reference range (normal/high/low/critical); resulting notifies the patient; isolation + patient-sees-own; pagination cap.
- Flutter: widget tests for order-from-visit and patient results view (with flags), faked services.

## Acceptance criteria
- End-to-end: order tests → track → capture results (with abnormal-flagging) → patient alert, optionally invoiced; attached PDFs use object storage; multi-tenant safe.
- Backend + app suites green; migration up/down clean; README/docs updated.
- Focused commits (`feat(lab): catalog + order/result models + migration`, `feat(lab): ordering + results API with flagging`, `feat(apps): order-from-visit + patient results`, `test`).

## STOP
Summarize: the lab model, status lifecycle, result-flagging logic, screens, and test count. Next feature: ABDM/ABHA (`prompts/PROMPT_feature_abdm_abha.md`) — the heaviest, external-gated one.
