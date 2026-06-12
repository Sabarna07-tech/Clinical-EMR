import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/ai_assist_models.dart';
import 'package:clinic_emr/services/ai_assist_service.dart';
import 'package:clinic_emr/services/gemini_clinical_service.dart';

// Mocking the low-level Gemini Clinical Service
class MockGeminiClinicalService extends GeminiClinicalService {
  String? mockVisitResponse;
  String? mockReportResponse;
  String? mockHistoryResponse;
  bool shouldThrow = false;

  @override
  Future<StructuredVisitDraft?> parseVisitText(String freeText) async {
    if (shouldThrow) throw Exception('API Timeout');
    if (mockVisitResponse == null) return null;
    return StructuredVisitDraft.fromJson(jsonDecode(mockVisitResponse!));
  }

  @override
  Future<StructuredReportSummary?> analyzeReportText(String reportContent) async {
    if (shouldThrow) throw Exception('API Timeout');
    if (mockReportResponse == null) return null;
    return StructuredReportSummary.fromJson(jsonDecode(mockReportResponse!));
  }

  @override
  Future<StructuredHistorySummary?> summarizePatientHistory(String pastVisits) async {
    if (shouldThrow) throw Exception('API Timeout');
    if (mockHistoryResponse == null) return null;
    return StructuredHistorySummary.fromJson(jsonDecode(mockHistoryResponse!));
  }
}

// Subclass AiAssistService to bypass the SharedPreferences DB Key check during tests
class TestAiAssistService extends AiAssistService {
  final bool isKeyAvailable;

  TestAiAssistService({required GeminiClinicalService geminiService, this.isKeyAvailable = true})
      : super(geminiService: geminiService);

  @override
  Future<bool> isAiAvailable() async {
    return isKeyAvailable;
  }
}

void main() {
  group('AI Assist Service Tests', () {
    late MockGeminiClinicalService mockGemini;
    late TestAiAssistService aiService;

    setUp(() {
      mockGemini = MockGeminiClinicalService();
      aiService = TestAiAssistService(geminiService: mockGemini);
    });

    test('isAiAvailable respects the override', () async {
      final noKeyService = TestAiAssistService(geminiService: mockGemini, isKeyAvailable: false);
      expect(await noKeyService.isAiAvailable(), isFalse);
      
      final yesKeyService = TestAiAssistService(geminiService: mockGemini, isKeyAvailable: true);
      expect(await yesKeyService.isAiAvailable(), isTrue);
    });

    test('smartParseVisit returns null if dictation is empty', () async {
      final result = await aiService.smartParseVisit('   ');
      expect(result, isNull);
    });

    test('smartParseVisit returns null if AI is unavailable', () async {
      final noKeyService = TestAiAssistService(geminiService: mockGemini, isKeyAvailable: false);
      mockGemini.mockVisitResponse = '{"symptoms": "fever"}';
      
      final result = await noKeyService.smartParseVisit('patient has fever');
      expect(result, isNull);
    });

    test('smartParseVisit correctly parses structured JSON', () async {
      mockGemini.mockVisitResponse = '''
      {
        "symptoms": "Fever for 3 days",
        "diagnosis_summary": "Viral Fever",
        "advice_lines": ["Drink plenty of fluids", "Rest"],
        "follow_up_note": "After 5 days",
        "medicines": [
          {
            "medicine_name": "Paracetamol",
            "dosage": "500mg",
            "frequency": "1-1-1",
            "duration": "5 days",
            "instructions": "After meals"
          }
        ],
        "investigation_candidates": ["CBC"]
      }
      ''';

      final result = await aiService.smartParseVisit('Fever for 3 days, Viral Fever. Paracetamol 500mg tid 5 days. Drink fluids, rest. CBC. Follow up 5 days.');
      
      expect(result, isNotNull);
      expect(result!.symptoms, 'Fever for 3 days');
      expect(result.diagnosisSummary, 'Viral Fever');
      expect(result.adviceLines, ['Drink plenty of fluids', 'Rest']);
      expect(result.followUpNote, 'After 5 days');
      expect(result.medicines.length, 1);
      expect(result.medicines[0].medicineName, 'Paracetamol');
      expect(result.investigationCandidates, ['CBC']);
    });

    test('smartParseVisit handles graceful failure on exception', () async {
      mockGemini.shouldThrow = true;
      
      final result = await aiService.smartParseVisit('Patient has headache');
      expect(result, isNull); // The underlying Gemini service catches the throw and returns null
    });

    test('analyzeReport returns correctly parsed summary', () async {
      mockGemini.mockReportResponse = '''
      {
        "report_date": "2024-03-10",
        "test_names": ["CBC", "Lipid Profile"],
        "values": [
          {
            "test_name": "Hemoglobin",
            "value": "11.2",
            "unit": "g/dL",
            "reference_range": "12-16",
            "is_abnormal": true
          }
        ],
        "abnormal_markers": ["Hemoglobin"],
        "short_summary": "Patient has mild anemia."
      }
      ''';

      final result = await aiService.analyzeReport('RAW OCR TEXT HERE');
      
      expect(result, isNotNull);
      expect(result!.reportDate, '2024-03-10');
      expect(result.testNames, ['CBC', 'Lipid Profile']);
      expect(result.abnormalMarkers, ['Hemoglobin']);
      expect(result.values.length, 1);
      expect(result.values[0].testName, 'Hemoglobin');
      expect(result.values[0].isAbnormal, isTrue);
      expect(result.shortSummary, 'Patient has mild anemia.');
    });

  });
}
