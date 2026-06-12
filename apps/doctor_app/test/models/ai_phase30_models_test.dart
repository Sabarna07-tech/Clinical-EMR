import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/ai_assist_models.dart';

void main() {
  group('Phase 30 AI Support Models - JSON Parsing & Fallbacks', () {
    test('StructuredRecordTriage parses complete JSON safely', () {
      final json = {
        'category': 'lab_test',
        'date': '2023-10-25',
        'key_terms': ['Cholesterol', 'High'],
        'short_summary': 'Slightly elevated cholesterol.',
      };
      
      final model = StructuredRecordTriage.fromJson(json);
      
      expect(model.category, 'lab_test');
      expect(model.date, '2023-10-25');
      expect(model.keyTerms.length, 2);
      expect(model.keyTerms[0], 'Cholesterol');
      expect(model.shortSummary, 'Slightly elevated cholesterol.');
    });

    test('StructuredRecordTriage handles missing/malformed JSON fields with safe defaults', () {
      final json = {
        'date': null,
        // missing category
        'key_terms': 'not_a_list', // Malformed type
        // missing short_summary
      };
      
      final model = StructuredRecordTriage.fromJson(json);
      
      expect(model.category, 'other'); // Default applied
      expect(model.date, ''); // Null safety fallback
      expect(model.keyTerms, isEmpty); // Malformed type fallback to empty list
      expect(model.shortSummary, ''); // Missing string fallback
    });

    test('StructuredMonitoringSummary parses complete JSON safely', () {
      final json = {
        'trend_summary': 'Glucose dropping over the week.',
        'flagged_changes': ['Spike on Tuesday', 'Hypo on Friday'],
        'attention_items': ['Review basal insulin config'],
      };
      
      final model = StructuredMonitoringSummary.fromJson(json);
      
      expect(model.trendSummary, 'Glucose dropping over the week.');
      expect(model.flaggedChanges.length, 2);
      expect(model.attentionItems.length, 1);
    });

    test('StructuredMonitoringSummary handles missing/malformed JSON fields', () {
      final json = {
        'trend_summary': null,
        'flagged_changes': [1, 2, 3], // Should cast ints to strings via .toString() mapping
        'attention_items': null,
      };
      
      final model = StructuredMonitoringSummary.fromJson(json);
      
      expect(model.trendSummary, '');
      expect(model.flaggedChanges, ['1', '2', '3']); // Verify toString() safety
      expect(model.attentionItems, isEmpty);
    });

    test('StructuredCommunicationDraft parses complete JSON safely', () {
      final json = {
        'title': 'Your Lab Results',
        'body': 'Everything looks fine.',
        'language': 'en',
      };
      
      final model = StructuredCommunicationDraft.fromJson(json);
      
      expect(model.title, 'Your Lab Results');
      expect(model.body, 'Everything looks fine.');
      expect(model.language, 'en');
    });

    test('StructuredCommunicationDraft handles missing/malformed JSON fields', () {
      final Map<String, dynamic> json = {};
      
      final model = StructuredCommunicationDraft.fromJson(json);
      
      expect(model.title, '');
      expect(model.body, '');
      expect(model.language, 'en'); // Default fallback
    });

    test('StructuredAppointmentTriage parses complete JSON safely', () {
      final json = {
        'urgency_hint': 'Routine',
        'suggested_specialty': 'Cardiology',
        'suggested_duration': '30',
      };
      
      final model = StructuredAppointmentTriage.fromJson(json);
      
      expect(model.urgencyHint, 'Routine');
      expect(model.suggestedSpecialty, 'Cardiology');
      expect(model.suggestedDuration, '30');
    });

    test('StructuredAppointmentTriage handles missing/malformed JSON fields', () {
      final json = {
        'urgency_hint': null,
        // missing specialty
        // missing duration
      };
      
      final model = StructuredAppointmentTriage.fromJson(json);
      
      expect(model.urgencyHint, '');
      expect(model.suggestedSpecialty, '');
      expect(model.suggestedDuration, '15'); // Default duration
    });
  });
}
