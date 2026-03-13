/// clinic_local_cache — SQLite wrapper and migrations for the Clinical EMR platform.
///
/// Exposes [DatabaseHelper] as the primary API.
/// ```dart
/// import 'package:clinic_local_cache/local_cache.dart';
/// final db = DatabaseHelper.instance;
/// ```
library clinic_local_cache;

export 'database_helper.dart';
