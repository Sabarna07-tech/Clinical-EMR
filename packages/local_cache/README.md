# clinic_local_cache

The on-device SQLite layer: a `sqflite` wrapper plus the schema, its versioned
migrations, and the dev seeders. Currently at **schema version 19**.

It backs the doctor app's offline-first behavior — records are written locally
and reconciled with the API — so `database_helper.dart` owns the schema and the
`onUpgrade` path. Bumping the schema means adding a migration step there, never
editing an existing one: an installed app upgrades in place and will replay from
whatever version it happens to be on.

Depends on `clinic_domain` for the row shapes. Analyze-only; there is no test
suite here yet.

```bash
cd packages/local_cache && flutter pub get && flutter analyze
```
