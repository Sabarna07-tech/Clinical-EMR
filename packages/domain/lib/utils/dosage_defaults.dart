import '../models/medicine_master.dart';

/// A resolved (possibly partial) dosage regimen to pre-fill onto a newly
/// selected medicine row.
class DosageRegimen {
  final String? composition;
  final String? dosage;
  final String? frequency;
  final String? duration;
  final String? route;
  final String? timing;
  final String? quantity;
  final String? instructions;

  const DosageRegimen({
    this.composition,
    this.dosage,
    this.frequency,
    this.duration,
    this.route,
    this.timing,
    this.quantity,
    this.instructions,
  });

  static const empty = DosageRegimen();
}

/// Resolves smart defaults for a medicine the doctor just selected.
///
/// Resolution order: the doctor's own modal (most-used) regimen for this
/// exact drug — from `GET /v1/prescriptions/frequent` — takes priority, since
/// it reflects how *this* doctor actually prescribes it; otherwise the
/// curated offline formulary's common frequency/duration; otherwise blank,
/// left for the doctor to fill in manually. Favorites are intentionally not
/// consulted here — starring a favorite already fully populates the row by
/// itself (see `_addMedicineFromRegimen` in add_visit_screen.dart), so this
/// resolver only matters for the plain search-and-select path.
DosageRegimen resolveDosageDefaults({
  required String medicineName,
  List<Map<String, dynamic>> frequentMedicines = const [],
  MedicineMaster? formularyMatch,
}) {
  final normalized = medicineName.trim().toLowerCase();
  if (normalized.isEmpty) return DosageRegimen.empty;

  for (final entry in frequentMedicines) {
    final entryName = (entry['medicine_name'] as String?)?.trim().toLowerCase();
    if (entryName == normalized) {
      return DosageRegimen(
        composition: entry['composition'] as String?,
        dosage: entry['dosage'] as String?,
        frequency: entry['frequency'] as String?,
        duration: entry['duration'] as String?,
        route: entry['route'] as String?,
        timing: entry['timing'] as String?,
        quantity: entry['quantity'] as String?,
        instructions: entry['instructions'] as String?,
      );
    }
  }

  if (formularyMatch != null) {
    return DosageRegimen(
      frequency: formularyMatch.commonFrequency.isNotEmpty ? formularyMatch.commonFrequency : null,
      duration: formularyMatch.commonDuration.isNotEmpty ? formularyMatch.commonDuration : null,
    );
  }

  return DosageRegimen.empty;
}
