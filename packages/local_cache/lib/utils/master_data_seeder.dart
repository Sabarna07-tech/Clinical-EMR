import 'package:clinic_domain/models/advice_master.dart';
import 'package:clinic_domain/models/diagnosis_template.dart';
import 'package:clinic_domain/models/investigation_master.dart';
import 'package:clinic_domain/models/medicine_master.dart';
import 'package:clinic_domain/models/prescription_template.dart';

class MasterDataSeeder {
  static List<MedicineMaster> get medicines => const [];
  static List<InvestigationMaster> get investigations => const [];
  static List<AdviceMaster> get adviceLines => const [];
  static List<DiagnosisTemplate> get diagnosisTemplates => const [];
  static List<PrescriptionTemplate> get prescriptionTemplates => const [];
}
