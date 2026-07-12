# ABDM / ABHA integration

PulseDesk implements the **HIP (record publishing)** side of ABDM. HIU record pulling is intentionally phase 2.

## Feature flag and environments

The integration is entirely off by default: `ABDM_ENABLED=false`. When disabled, `/v1/abdm/*` returns 404 and no patient workflow changes. Enable the NHA sandbox with `ABDM_ENABLED=true`, `ABDM_ENV=sandbox`, `ABDM_CLIENT_ID`, `ABDM_CLIENT_SECRET`, `ABDM_HFR_ID`, and `ABDM_HPR_ID`. Set `ABDM_ENV=prod` only after NHA go-live approval. Production refuses to start with the flag enabled when any credential, HFR, or HPR identifier is missing.

`AbdmClient` is the only real gateway boundary. It uses NHA sandbox session/OTP/link paths; deployments may set `ABDM_BASE_URL` as NHA publishes approved gateway paths. Tests inject `MockAbdmClient`; no test makes a network call.

## Data and consent

ABHA enrolment is a two-step OTP process. Only a successful gateway verification writes `patients.abha_id` and `abha_address`; the former mock `/patients/{id}/abha/link` endpoint is retired. A patient must have an active `consent_logs` entry with `consent_type=abdm_data_share`, `status=granted`, and the exact ABDM consent artefact reference before HIP records can be served. Every share is audited without logging PHI or access tokens.

FHIR R4 collection bundles include `Patient`, consultation `Composition`, prescription `MedicationRequest`, report `DocumentReference`, vital/lab `Observation`, and lab `DiagnosticReport` resources.

## Human prerequisites — do not automate

1. Register the organisation for the NHA/ABDM sandbox and obtain client credentials.
2. Obtain the facility's HFR ID and each practitioner's HPR ID.
3. Complete NHA milestone and go-live certification before setting `ABDM_ENV=prod`.

These registrations and production approval are human-operated external steps; code cannot bypass them.
