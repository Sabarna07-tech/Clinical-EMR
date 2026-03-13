class StructuredVisitDraft {
  final String symptoms;
  final String diagnosisSummary;
  final List<String> adviceLines;
  final String followUpNote;
  final List<StructuredMedicineDraft> medicines;
  final List<String> investigationCandidates;

  StructuredVisitDraft({
    required this.symptoms,
    required this.diagnosisSummary,
    required this.adviceLines,
    required this.followUpNote,
    required this.medicines,
    required this.investigationCandidates,
  });

  factory StructuredVisitDraft.fromJson(Map<String, dynamic> json) {
    return StructuredVisitDraft(
      symptoms: json['symptoms'] ?? '',
      diagnosisSummary: json['diagnosis_summary'] ?? '',
      adviceLines: (json['advice_lines'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      followUpNote: json['follow_up_note'] ?? '',
      medicines: (json['medicines'] as List<dynamic>?)
              ?.map((e) => StructuredMedicineDraft.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      investigationCandidates:
          (json['investigation_candidates'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'symptoms': symptoms,
      'diagnosis_summary': diagnosisSummary,
      'advice_lines': adviceLines,
      'follow_up_note': followUpNote,
      'medicines': medicines.map((m) => m.toJson()).toList(),
      'investigation_candidates': investigationCandidates,
    };
  }
}

class StructuredMedicineDraft {
  final String medicineName;
  final String dosage;
  final String duration;
  final String frequency;
  final String instructions;

  StructuredMedicineDraft({
    required this.medicineName,
    required this.dosage,
    required this.duration,
    required this.frequency,
    required this.instructions,
  });

  factory StructuredMedicineDraft.fromJson(Map<String, dynamic> json) {
    return StructuredMedicineDraft(
      medicineName: json['medicine_name'] ?? '',
      dosage: json['dosage'] ?? '',
      duration: json['duration'] ?? '',
      frequency: json['frequency'] ?? '',
      instructions: json['instructions'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'medicine_name': medicineName,
      'dosage': dosage,
      'duration': duration,
      'frequency': frequency,
      'instructions': instructions,
    };
  }
}

class StructuredReportSummary {
  final String reportDate;
  final List<String> testNames;
  final List<ReportValue> values;
  final List<String> abnormalMarkers;
  final String shortSummary;

  StructuredReportSummary({
    required this.reportDate,
    required this.testNames,
    required this.values,
    required this.abnormalMarkers,
    required this.shortSummary,
  });

  factory StructuredReportSummary.fromJson(Map<String, dynamic> json) {
    return StructuredReportSummary(
      reportDate: json['report_date'] ?? '',
      testNames: (json['test_names'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      values: (json['values'] as List<dynamic>?)
              ?.map((e) => ReportValue.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      abnormalMarkers: (json['abnormal_markers'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      shortSummary: json['short_summary'] ?? '',
    );
  }
}

class ReportValue {
  final String testName;
  final String value;
  final String unit;
  final String referenceRange;
  final bool isAbnormal;

  ReportValue({
    required this.testName,
    required this.value,
    required this.unit,
    required this.referenceRange,
    required this.isAbnormal,
  });

  factory ReportValue.fromJson(Map<String, dynamic> json) {
    return ReportValue(
      testName: json['test_name'] ?? '',
      value: json['value'] ?? '',
      unit: json['unit'] ?? '',
      referenceRange: json['reference_range'] ?? '',
      isAbnormal: json['is_abnormal'] ?? false,
    );
  }
}

class StructuredHistorySummary {
  final List<String> activeProblems;
  final List<String> recentMedications;
  final List<String> recentInvestigations;
  final String followUpContext;

  StructuredHistorySummary({
    required this.activeProblems,
    required this.recentMedications,
    required this.recentInvestigations,
    required this.followUpContext,
  });

  factory StructuredHistorySummary.fromJson(Map<String, dynamic> json) {
    return StructuredHistorySummary(
      activeProblems: (json['active_problems'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      recentMedications: (json['recent_medications'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      recentInvestigations:
          (json['recent_investigations'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      followUpContext: json['follow_up_context'] ?? '',
    );
  }
}

// ---------------------------------------------------------------------------
// Phase 30: AI Support for Patient-Originated Flows Models
// ---------------------------------------------------------------------------

class StructuredRecordTriage {
  final String category;
  final String date;
  final List<String> keyTerms;
  final String shortSummary;

  StructuredRecordTriage({
    required this.category,
    required this.date,
    required this.keyTerms,
    required this.shortSummary,
  });

  factory StructuredRecordTriage.fromJson(Map<String, dynamic> json) {
    return StructuredRecordTriage(
      category: json['category'] ?? 'other',
      date: json['date'] ?? '',
      keyTerms: (json['key_terms'] is List) ? (json['key_terms'] as List).map((e) => e.toString()).toList() : [],
      shortSummary: json['short_summary'] ?? '',
    );
  }
}

class StructuredMonitoringSummary {
  final String trendSummary;
  final List<String> flaggedChanges;
  final List<String> attentionItems;

  StructuredMonitoringSummary({
    required this.trendSummary,
    required this.flaggedChanges,
    required this.attentionItems,
  });

  factory StructuredMonitoringSummary.fromJson(Map<String, dynamic> json) {
    return StructuredMonitoringSummary(
      trendSummary: json['trend_summary'] ?? '',
      flaggedChanges: (json['flagged_changes'] is List) ? (json['flagged_changes'] as List).map((e) => e.toString()).toList() : [],
      attentionItems: (json['attention_items'] is List) ? (json['attention_items'] as List).map((e) => e.toString()).toList() : [],
    );
  }
}

class StructuredCommunicationDraft {
  final String title;
  final String body;
  final String language;

  StructuredCommunicationDraft({
    required this.title,
    required this.body,
    required this.language,
  });

  factory StructuredCommunicationDraft.fromJson(Map<String, dynamic> json) {
    return StructuredCommunicationDraft(
      title: json['title'] ?? '',
      body: json['body'] ?? '',
      language: json['language'] ?? 'en',
    );
  }
}

class StructuredAppointmentTriage {
  final String urgencyHint;
  final String suggestedSpecialty;
  final String suggestedDuration;

  StructuredAppointmentTriage({
    required this.urgencyHint,
    required this.suggestedSpecialty,
    required this.suggestedDuration,
  });

  factory StructuredAppointmentTriage.fromJson(Map<String, dynamic> json) {
    return StructuredAppointmentTriage(
      urgencyHint: json['urgency_hint'] ?? '',
      suggestedSpecialty: json['suggested_specialty'] ?? '',
      suggestedDuration: json['suggested_duration'] ?? '15',
    );
  }
}
