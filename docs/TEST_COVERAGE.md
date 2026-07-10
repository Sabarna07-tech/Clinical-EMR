# Test Coverage Map

A candid picture of what's tested across PulseDesk, broken down by test
*type* (not just count), plus an honest list of what still isn't covered.
This is a map, not a "100%" claim — use it to decide where the next test
should go, and to know what a green CI run does and doesn't prove.

## Per-target counts

| Target | Count | Types |
| --- | --- | --- |
| `backend/api` (pytest) | 202 | API integration tests (request → DB → response), auth/rate-limit, multi-tenant isolation, WebSocket relays |
| `backend/ai-service` (pytest) | 8 | JWT-gated proxy behavior |
| `apps/doctor_app` (flutter test) | 180 | Model/service unit tests, widget tests, tap/enterText interaction tests |
| `apps/doctor_app` (integration_test) | 1 | End-to-end happy path (device/emulator required) |
| `apps/patient_app` (flutter test) | 31 | Widget tests, tap/enterText interaction tests, provider unit tests |
| `apps/patient_app` (integration_test) | 1 | End-to-end happy path (device/emulator required) |
| `apps/admin_app` (flutter test) | 2 | Widget tests (ambulance) — out of scope for this pass, see below |
| `packages/domain` | 6 | Model round-trips |
| `packages/api_client` | 10 | Silent token refresh, single-flight, session expiry |
| `packages/ui_widgets` | 27 (18 in CI + 9 golden, local-only) | `AsyncStateView` loading/empty/error+retry; card component widget tests; golden-image tests for AppCard/MetricCard/ListItemCard/SectionCard/ShimmerLoading (see [docs/DESIGN_SYSTEM.md](DESIGN_SYSTEM.md)) |

## What this pass added

Before this pass, `doctor_app` and `patient_app` were unit/service-heavy but
thin on **widget tests** (does the screen render correctly?), **interaction
tests** (does tapping/typing actually do the right thing and navigate
correctly?), and had **no end-to-end flow** at all. This pass raised the
floor on both apps (admin_app is covered by its own separate prompt/run).

### patient_app — 8 new tests (widget + interaction)

| File | Covers |
| --- | --- |
| `test/screens/patient_login_flow_test.dart` (4) | OTP login: request → verify; reveal-after-verify routing (existing phone → real navigation to home; new phone → registration form revealed in place, no navigation); loading spinner while the request is in flight; inline error on a failed request |
| `test/screens/doctor_booking_flow_test.dart` (1) | Full booking flow: discover → pick doctor → pick slot → confirm → real navigation to the success screen |
| `test/screens/patient_records_screen_test.dart` (+2, alongside the existing error+retry test) | List renders from a fake service; empty state (no records, no visits) |
| `test/screens/ambulance_screens_test.dart` (+1, alongside existing fare-estimate/tracking-render tests) | Full request flow: pick vehicle type → confirm → real navigation (`pushReplacement`) to the tracking screen |

### doctor_app — 9 new tests (widget + interaction)

| File | Covers |
| --- | --- |
| `test/screens/staff_login_flow_test.dart` (4) | Staff OTP login → real navigation to PIN setup; loading/error states; invalid-OTP error |
| `test/screens/add_visit_flow_test.dart` (1) | Enter symptoms, add a medicine row, the CDSS/allergy warning banner renders from a **faked** safety service, Save submits to the (faked) visit + prescription APIs and signs the prescription |
| `test/screens/appointment_request_inbox_test.dart` (4) | Pending request renders; approve moves it to Processed; reject updates it; empty inbox state; failed-fetch error state |

Two production issues surfaced by writing these tests (both fixed, both
minimal, neither changes user-visible behavior otherwise):

1. **`AddVisitScreen` had no injection seam.** It constructed
   `ApiVisitRepository()` / `ApiPrescriptionRepository()` /
   `ApiClinicalSafetyService()` directly, so there was no way to fake the
   CDSS/allergy check or the save flow without a live backend. Added three
   optional constructor parameters (defaulting to the real implementations —
   existing call sites are unaffected).
2. **Genuine crash bug in `AppointmentProvider.loadAppointments()`.** It
   called `notifyListeners()` synchronously as its first statement, before
   any `await`. The very first time `AppointmentRequestInboxScreen` mounts,
   `AsyncStateView.initState()` calls this synchronously during the build
   phase, which crashes with *"setState() or markNeedsBuild() called during
   build."* Deferred that call to a microtask — the same pattern already
   used correctly elsewhere (e.g. `PatientDashboardProvider.loadRecords()`).

### End-to-end (`integration_test/`)

One full happy path per app, driving the **real** app widget tree
(`PatientApp` / `ClinicApp` from each `lib/main.dart`), not a hand-built test
harness:

- **patient**: launch → OTP login (request → verify) → land on the home
  tabbed shell → open Records.
- **doctor**: launch → staff OTP login → PIN setup → home → open a
  (seeded) patient → add a visit → visit persists to the local cache.

Both apps gained a small constructor DI seam so the network-touching pieces
can be faked without a live backend:

- `PatientApp(repository:, authRepository:)` — the `repository` seam already
  existed; added `authRepository` alongside it.
- `ClinicApp(authProvider:)` already existed and was reused as-is — the
  e2e test constructs an `AuthProvider` with a stubbed `ApiStaffRepository`.

The doctor e2e also seeds an active doctor + one patient directly into the
local sqlite cache (bypassing the UI) so there's something to open, and sets
`offline_mode: true` via `SharedPreferences` so Save Visit writes straight to
the local cache instead of attempting a live network call.

Run:

```bash
cd apps/patient_app && flutter test integration_test/app_test.dart -d <device-id>
cd apps/doctor_app  && flutter test integration_test/app_test.dart -d <device-id>
```

`integration_test` runs the actual compiled app, so it needs a real target —
an Android/iOS device or emulator, or a desktop build (Windows needs the
C++ ATL component for `flutter_secure_storage`'s Windows plugin; Linux needs
GTK3 dev libraries, and even then both apps' `DatabaseHelper` calls plain
`sqflite` — a mobile-only native plugin — without ever initializing
`sqflite_common_ffi`, so a desktop run would hit a `MissingPluginException`
regardless). `patient_app` also has no `linux/` platform folder at all
(only `android`/`windows`), so there's no way to build it for a headless
Linux CI runner in the first place.

**CI wiring:** the `integration_tests` job in
`.github/workflows/flutter.yml` runs these against a real Android emulator
(KVM), but it is **not** part of the push/PR gate — it only fires on the
nightly `schedule` trigger or a manual `workflow_dispatch` ("Run workflow"
in the Actions tab), and runs with `continue-on-error: true`. This is
deliberate, for two independent reasons: (1) headless execution on the
standard `ubuntu-latest` push runner isn't possible for the structural
reasons above, not just difficult, and (2) the `reactivecircus/android-emulator-runner`
provisioning step is occasionally flaky infra unrelated to app code — a
failure there shouldn't ever red the push pipeline. The blocking push gate
is `test_patient_app` / `test_doctor_app` / `test_packages` (widget/unit
tests only, no emulator).

**Local verification note:** in this repo's Windows dev sandbox, running
these against the Android emulator hit two environment-specific issues
unrelated to the test code: (1) Gradle's transform cache repeatedly
corrupted mid-build (`Could not move temporary workspace ... to immutable
location`), traced to stray/orphaned Gradle daemons and stale temp
directories, and (2) once past that, Kotlin's incremental compiler crashed
computing a relative path between the pub cache on `C:` and the project on
`E:` (`this and base files have different roots`) — a known Gradle/Kotlin
limitation when a project and its caches span different Windows drive
letters. Neither is fixable from the app's Dart code. Both tests are
`flutter analyze`-clean and were verified by careful reading of the actual
screens/providers/repositories they drive; the CI job runs on a single-drive
Linux runner and should not hit either issue, but — being nightly/manual
rather than on every push — that hasn't yet been confirmed by an actual
green run at the time of writing. Trigger it manually (Actions tab → Flutter
CI → Run workflow) to check.

## Honest gaps — what's still not covered

**patient_app screens with no widget test:** `family_accounts_screen`,
`home_dashboard_screen` (touched only indirectly, via the login test's
bottom-nav labels), `main_shell` tab-switching itself, `notifications_screen`,
`patient_appointments_screen`, `payments_screen`, `telehealth_screen`.

**doctor_app screens with no widget test:** the large majority of screens —
`about_screen`, `add_appointment_screen`, `add_staff_modal`,
`analytics_screen`, `appointments_screen`, `backup_settings_screen`,
`billing_history_screen`, `clinic_settings_screen`, `create_invoice_screen`,
`daily_summary_screen`, `doctor_discoverability_screen`,
`edit_patient_screen`, `follow_up_due_screen`, `home_screen` (reached in
passing by `widget_test.dart`, but no dedicated interaction test),
`medication_history_screen`, `monitoring_alerts_screen`,
`patient_communication_screen`, `patient_monitoring_screen`,
`pilot_feedback_screen`, `record_intake_center_screen`,
`recycle_bin_screen`, `reports_screen`, `slot_management_screen`,
`staff_management_screen` (provider is unit-tested; the screen's own UI
isn't), `telehealth_screen`, `workflow_hub_screen`. Many of these are
lower-traffic admin/reporting screens; this list is the known map, not a
secret backlog — prioritize by actual usage if picking up from here.

**End-to-end (`integration_test`):** only **one** happy path per app.
Not covered as e2e flows: booking, ambulance request/tracking, telehealth,
payments, family/proxy accounts (patient); prescription build→sign as its
own flow, billing/invoicing, staff management, analytics, telehealth
(doctor). The admin_app has no e2e at all (it's covered by its own separate
prompt/run and currently sits at 2 widget tests total).

**Error/empty states:** covered on the screens this pass touched (records,
appointment inbox) via `AsyncStateView`; most of the untested screens above
also render loading/empty/error states that have never been exercised.

## Expected green state

| Suite | Result |
| --- | --- |
| `backend/api` pytest | 202/202 |
| `backend/ai-service` pytest | 8/8 |
| `apps/doctor_app` analyze / test | clean / 180 pass |
| `apps/patient_app` analyze / test | clean / 31 pass |
| `apps/admin_app` analyze / test | info lints only / 2 pass |
| `apps/doctor_app` / `apps/patient_app` `integration_test` | 1 e2e each — needs a device/emulator; runs nightly/on-demand in CI (not on push), `continue-on-error`; see the CI wiring + local-verification notes above |
| `packages/domain` / `api_client` / `local_cache` | clean analyze; 6 / 10 tests respectively |
| `packages/ui_widgets` | clean analyze; 18/18 in CI, 27/27 locally (incl. 9 golden) |
