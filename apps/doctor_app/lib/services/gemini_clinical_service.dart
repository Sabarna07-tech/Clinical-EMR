import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:clinic_domain/models/ai_assist_models.dart';
import 'settings_service.dart';

class GeminiClinicalService {
  final Future<String?> Function() _apiKeyProvider;

  GeminiClinicalService({
    Future<String?> Function()? apiKeyProvider,
  }) : _apiKeyProvider = apiKeyProvider ?? SettingsService.getGeminiApiKey;

  Future<GenerativeModel?> _buildModel() async {
    final apiKey = await _apiKeyProvider();
    if (apiKey == null || apiKey.trim().isEmpty) return null;

    return GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: apiKey.trim(),
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        temperature: 0.1, // Strict determinism
      ),
    );
  }

  /// Parses unstructured clinical free text/dictation into structured form fields.
  Future<StructuredVisitDraft?> parseVisitText(String freeText) async {
    if (freeText.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a brilliant medical AI assistant interpreting doctor's dictation or raw notes.
Extract and structure the information into the exact JSON schema provided below.
If a field is not mentioned, leave it empty or as an empty list.

JSON Schema:
{
  "symptoms": "String summarizing patient complaints",
  "diagnosis_summary": "String of current diagnosis",
  "advice_lines": ["Array of string", "Specific dietary or lifestyle advice"],
  "follow_up_note": "String for when they should return",
  "medicines": [
    {
      "medicine_name": "Name of drug",
      "dosage": "e.g. 500mg",
      "frequency": "e.g. 1-0-1 or twice daily",
      "duration": "e.g. 5 days",
      "instructions": "e.g. After meals"
    }
  ],
  "investigation_candidates": ["Array of lab tests", "e.g. CBC", "e.g. LFT"]
}

Raw Dictation:
"""
$freeText
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;

      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredVisitDraft.fromJson(map);
    } catch (e) {
      debugPrint('AI Parse Visit Failed: $e');
      return null;
    }
  }

  /// Analyzes a medical report text (from OCR/PDF) and returns key structured insights
  Future<StructuredReportSummary?> analyzeReportText(String reportContent) async {
    if (reportContent.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a clinical data extraction engine. Analyze the following medical lab report text.
Extract tests, identify abnormal values, and provide a short clinical summary.

JSON Schema:
{
  "report_date": "Extracted date if found",
  "test_names": ["List", "Of", "Tests", "Ordered"],
  "values": [
    {
      "test_name": "Hemoglobin",
      "value": "11.2",
      "unit": "g/dL",
      "reference_range": "12-16",
      "is_abnormal": true
    }
  ],
  "abnormal_markers": ["Hemoglobin", "WBC"],
  "short_summary": "Brief 1-2 sentence doctor-facing summary of the major findings."
}

Report Text:
"""
$reportContent
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;

      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredReportSummary.fromJson(map);
    } catch (e) {
      debugPrint('AI Parse Report Failed: $e');
      return null;
    }
  }

  /// Summarizes historical patient data into active problems and context for the busy doctor.
  Future<StructuredHistorySummary?> summarizePatientHistory(String compressedHistory) async {
    if (compressedHistory.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a medical scribe summarizing a patient's historical visit records for the doctor's quick review before their next appointment.
Do NOT invent information. Only summarize the provided records.

JSON Schema:
{
  "active_problems": ["List of chronic or ongoing issues"],
  "recent_medications": ["List of drugs prescribed recently"],
  "recent_investigations": ["Tests ordered recently"],
  "follow_up_context": "What the doctor should check on today based on past follow-up notes."
}

Compressed Historical Records:
"""
$compressedHistory
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;

      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredHistorySummary.fromJson(map);
    } catch (e) {
      debugPrint('AI Summarize History Failed: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Phase 30: AI Support for Patient-Originated Flows prompt methods
  // ---------------------------------------------------------------------------

  Future<StructuredRecordTriage?> triageInboundRecord(String rawText) async {
    if (rawText.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a medical triage assistant. Analyze this inbound medical record text.
Determine its category, date, key terms, and provide a short summary for the doctor.

Allowed categories: "lab_test", "prescription", "scan", "discharge_summary", "vaccination", "consultation_note", "invoice", "other".

JSON Schema:
{
  "category": "String (one of the allowed categories)",
  "date": "Extracted date if any",
  "key_terms": ["Array of string", "Key medical terms"],
  "short_summary": "1-2 lines summarizing the record"
}

Record Text:
"""
$rawText
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;
      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredRecordTriage.fromJson(map);
    } catch (e) {
      debugPrint('AI Triage Inbound Record Failed: $e');
      return null;
    }
  }

  Future<StructuredMonitoringSummary?> summarizeMonitoringLogs(String logsJson) async {
    if (logsJson.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a remote patient monitoring assistant. Review these recent vitals and glucose logs.
Identify the overall trend, any flagged/abnormal changes, and specific items needing doctor attention.

JSON Schema:
{
  "trend_summary": "Short paragraph summarizing the trend",
  "flagged_changes": ["Array of string", "Dangerous or significant changes"],
  "attention_items": ["Array of string", "What the doctor should do/tell the patient"]
}

Monitoring Logs:
"""
$logsJson
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;
      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredMonitoringSummary.fromJson(map);
    } catch (e) {
      debugPrint('AI Summarize Monitoring Logs Failed: $e');
      return null;
    }
  }

  Future<StructuredCommunicationDraft?> draftPatientCommunication(String contextInfo, String patientLanguage, String type) async {
    if (contextInfo.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a clinical communications assistant drafting a message to a patient.
The message type is "$type".
Write the draft in the patient's language: "$patientLanguage".
Make it professional, empathetic, and clear. Do not invent medical advice not in the context.

JSON Schema:
{
  "title": "Short subject line",
  "body": "The body of the message",
  "language": "The ISO language code used"
}

Context for Message:
"""
$contextInfo
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;
      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredCommunicationDraft.fromJson(map);
    } catch (e) {
      debugPrint('AI Draft Communication Failed: $e');
      return null;
    }
  }

  Future<StructuredAppointmentTriage?> triageAppointmentRequest(String requestNote) async {
    if (requestNote.trim().isEmpty) return null;
    
    final model = await _buildModel();
    if (model == null) return null;

    final prompt = '''
You are a clinic scheduling assistant. Analyze this appointment request note from a patient.
Suggest urgency, relevant specialty if applicable, and duration.

JSON Schema:
{
  "urgency_hint": "e.g., Routine, Urgent, Emergency",
  "suggested_specialty": "e.g., General, Cardiology",
  "suggested_duration": "e.g., 15, 30"
}

Patient Request Note:
"""
$requestNote
"""
''';

    try {
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 15));
      if (response.text == null || response.text!.isEmpty) return null;
      final map = jsonDecode(response.text!) as Map<String, dynamic>;
      return StructuredAppointmentTriage.fromJson(map);
    } catch (e) {
      debugPrint('AI Triage Appointment Request Failed: $e');
      return null;
    }
  }
}

