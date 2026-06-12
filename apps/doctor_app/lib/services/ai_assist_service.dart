import 'package:flutter/foundation.dart';
import 'package:clinic_domain/models/ai_assist_models.dart';
import '../services/settings_service.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'gemini_clinical_service.dart';
import 'package:intl/intl.dart';

class AiAssistService {
  final GeminiClinicalService _geminiService;
  
  AiAssistService({GeminiClinicalService? geminiService}) 
    : _geminiService = geminiService ?? GeminiClinicalService();

  Future<bool> isAiAvailable() async {
    final apiKey = await SettingsService.getGeminiApiKey();
    return apiKey != null && apiKey.trim().isNotEmpty;
  }

  /// Parses raw doctor dictation into a structured draft for the Add Visit form.
  Future<StructuredVisitDraft?> smartParseVisit(String dictation) async {
    if (!await isAiAvailable() || dictation.trim().isEmpty) return null;
    try {
      return await _geminiService.parseVisitText(dictation);
    } catch (e) {
      debugPrint('AI Assist smartParseVisit Error: $e');
      return null;
    }
  }

  /// Compresses the last N visits into a targeted timeline string and requests an AI summary.
  Future<StructuredHistorySummary?> getPatientInsights(String patientId, {int limit = 5}) async {
    if (!await isAiAvailable()) return null;

    final visits = await DatabaseHelper.instance.getVisitsForPatient(patientId);
    if (visits.isEmpty) return null;

    // Sort by date descending and take top N
    visits.sort((a, b) => b.date.compareTo(a.date));
    final recentVisits = visits.take(limit).toList();

    final buffer = StringBuffer();
    for (final v in recentVisits) {
      final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.parse(v.date));
      buffer.writeln('Visit Date: $dateStr');
      if (v.diagnosis.isNotEmpty) buffer.writeln('Diagnosis: ${v.diagnosis}');
      if (v.symptoms.isNotEmpty) buffer.writeln('Symptoms: ${v.symptoms}');
      if (v.investigation.isNotEmpty) buffer.writeln('Investigations: ${v.investigation}');
      if (v.notes.isNotEmpty) buffer.writeln('FollowUp: ${v.notes}');
      
      final meds = await DatabaseHelper.instance.getMedicinesForVisit(v.visitId!);
      if (meds.isNotEmpty) {
        final medStrings = meds.map((m) => '${m.medicineName} ${m.dosage} (${m.frequency} x ${m.duration})');
        buffer.writeln('Medications: ${medStrings.join(', ')}');
      }
      buffer.writeln('---');
    }

    return await _geminiService.summarizePatientHistory(buffer.toString());
  }

  /// Extracts structured insights from raw OCR or PDF text
  Future<StructuredReportSummary?> analyzeReport(String rawReportText) async {
    if (!await isAiAvailable() || rawReportText.trim().isEmpty) return null;
    return await _geminiService.analyzeReportText(rawReportText);
  }

  // ---------------------------------------------------------------------------
  // Phase 30: AI Support for Patient-Originated Flows Orchestrators
  // ---------------------------------------------------------------------------

  /// Triages an inbound record (categorization, key terms, summary)
  Future<StructuredRecordTriage?> getRecordTriageDraft(String rawRecordText) async {
    if (!await isAiAvailable() || rawRecordText.trim().isEmpty) return null;
    try {
      return await _geminiService.triageInboundRecord(rawRecordText);
    } catch (e) {
      debugPrint('AI Assist getRecordTriageDraft Error: $e');
      return null;
    }
  }

  /// Summarizes recent vitals and glucose logs for monitoring
  Future<StructuredMonitoringSummary?> getMonitoringSummary(String logsJson) async {
    if (!await isAiAvailable() || logsJson.trim().isEmpty) return null;
    try {
      return await _geminiService.summarizeMonitoringLogs(logsJson);
    } catch (e) {
      debugPrint('AI Assist getMonitoringSummary Error: $e');
      return null;
    }
  }

  /// Drafts a communication message in the patient's language
  Future<StructuredCommunicationDraft?> getCommunicationDraft(String contextInfo, String patientLanguage, String type) async {
    if (!await isAiAvailable() || contextInfo.trim().isEmpty) return null;
    try {
      return await _geminiService.draftPatientCommunication(contextInfo, patientLanguage, type);
    } catch (e) {
      debugPrint('AI Assist getCommunicationDraft Error: $e');
      return null;
    }
  }

  /// Triages an appointment request note (urgency, specialty, duration)
  Future<StructuredAppointmentTriage?> getAppointmentTriage(String requestNote) async {
    if (!await isAiAvailable() || requestNote.trim().isEmpty) return null;
    try {
      return await _geminiService.triageAppointmentRequest(requestNote);
    } catch (e) {
      debugPrint('AI Assist getAppointmentTriage Error: $e');
      return null;
    }
  }
}


