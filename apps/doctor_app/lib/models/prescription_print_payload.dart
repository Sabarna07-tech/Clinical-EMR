class DoctorDisplay {
  final String name;
  final String qualification;
  final String specialization;
  final String registrationNumber;
  final String signaturePath;

  const DoctorDisplay({
    required this.name,
    required this.qualification,
    required this.specialization,
    required this.registrationNumber,
    required this.signaturePath,
  });
}

class ClinicDisplay {
  final String name;
  final String address;
  final String phone;
  final String logoPath;

  const ClinicDisplay({
    required this.name,
    required this.address,
    required this.phone,
    required this.logoPath,
  });
}

class PatientDisplay {
  final String patientId; // Formatted ID, e.g. "PT-001"
  final String name;
  final String ageAndSex;
  final String phone;
  final String date;

  const PatientDisplay({
    required this.patientId,
    required this.name,
    required this.ageAndSex,
    required this.phone,
    required this.date,
  });
}

class TranslatableMedicine {
  final String originalName;
  final String dosage;
  final String frequency;
  final String duration;
  final String originalInstruction;
  final String? translatedInstruction;

  const TranslatableMedicine({
    required this.originalName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    required this.originalInstruction,
    this.translatedInstruction,
  });

  TranslatableMedicine copyWith({
    String? originalName,
    String? dosage,
    String? frequency,
    String? duration,
    String? originalInstruction,
    String? translatedInstruction,
  }) {
    return TranslatableMedicine(
      originalName: originalName ?? this.originalName,
      dosage: dosage ?? this.dosage,
      frequency: frequency ?? this.frequency,
      duration: duration ?? this.duration,
      originalInstruction: originalInstruction ?? this.originalInstruction,
      translatedInstruction: translatedInstruction ?? this.translatedInstruction,
    );
  }
}

class TranslatableContent {
  final List<TranslatableMedicine> medicines;
  final List<String> adviceLines;
  final String diagnosisSummary;
  final String followUpNote;

  const TranslatableContent({
    required this.medicines,
    required this.adviceLines,
    required this.diagnosisSummary,
    required this.followUpNote,
  });

  TranslatableContent copyWith({
    List<TranslatableMedicine>? medicines,
    List<String>? adviceLines,
    String? diagnosisSummary,
    String? followUpNote,
  }) {
    return TranslatableContent(
      medicines: medicines ?? this.medicines,
      adviceLines: adviceLines ?? this.adviceLines,
      diagnosisSummary: diagnosisSummary ?? this.diagnosisSummary,
      followUpNote: followUpNote ?? this.followUpNote,
    );
  }
}

class PrescriptionPrintPayload {
  final DoctorDisplay doctor;
  final ClinicDisplay clinic;
  final PatientDisplay patient;
  final TranslatableContent content;
  final String printLanguageCode;

  const PrescriptionPrintPayload({
    required this.doctor,
    required this.clinic,
    required this.patient,
    required this.content,
    required this.printLanguageCode,
  });

  /// Factory block to copy payload with new translated content
  PrescriptionPrintPayload copyWithTranslatedContent(TranslatableContent newContent, String targetLanguage) {
    return PrescriptionPrintPayload(
      doctor: doctor,
      clinic: clinic,
      patient: patient,
      content: newContent,
      printLanguageCode: targetLanguage,
    );
  }

  PrescriptionPrintPayload copyWith({
    DoctorDisplay? doctor,
    ClinicDisplay? clinic,
    PatientDisplay? patient,
    TranslatableContent? content,
    String? printLanguageCode,
  }) {
    return PrescriptionPrintPayload(
      doctor: doctor ?? this.doctor,
      clinic: clinic ?? this.clinic,
      patient: patient ?? this.patient,
      content: content ?? this.content,
      printLanguageCode: printLanguageCode ?? this.printLanguageCode,
    );
  }
}
