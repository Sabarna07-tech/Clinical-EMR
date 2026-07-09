# clinic_domain

The shared domain models (37 of them: patients, visits, prescriptions,
appointments, invoices, ambulance requests, audit logs, …) used by all three
Flutter apps.

These are plain Dart data classes with `fromJson` / `toJson` and no I/O: no HTTP,
no database, no Flutter widgets. That is the point — the apps and the local cache
can each depend on the same shapes without depending on each other. If a model
starts wanting to fetch or persist something, that logic belongs in the app's
service layer or in `clinic_local_cache`, not here.

```bash
cd packages/domain && flutter analyze && flutter test   # 6 tests
```
