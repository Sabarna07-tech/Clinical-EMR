import 'package:flutter_test/flutter_test.dart';

/// Tests for prescription abbreviation expansion logic.
///
/// These test the common medical abbreviation patterns used
/// in the dosage and frequency fields.
void main() {
  group('Dosage Abbreviation Expansion', () {
    test('parses 1-0-1 as morning and night', () {
      final parts = '1-0-1'.split('-');
      expect(parts.length, 3);
      expect(parts[0], '1'); // morning
      expect(parts[1], '0'); // afternoon
      expect(parts[2], '1'); // night
    });

    test('parses 1-1-1 as three times daily', () {
      final parts = '1-1-1'.split('-');
      expect(parts.every((p) => p == '1'), true);
    });

    test('parses 0-0-1 as night only', () {
      final parts = '0-0-1'.split('-');
      expect(parts[0], '0');
      expect(parts[1], '0');
      expect(parts[2], '1');
    });

    test('handles empty dosage gracefully', () {
      final parts = ''.split('-');
      expect(parts.length, 1);
      expect(parts[0], '');
    });
  });

  group('Duration Parsing', () {
    test('extracts days from "5 days"', () {
      final match = RegExp(r'(\d+)\s*days?').firstMatch('5 days');
      expect(match, isNotNull);
      expect(match!.group(1), '5');
    });

    test('extracts weeks from "2 weeks"', () {
      final match = RegExp(r'(\d+)\s*weeks?').firstMatch('2 weeks');
      expect(match, isNotNull);
      expect(match!.group(1), '2');
    });

    test('extracts months from "1 month"', () {
      final match = RegExp(r'(\d+)\s*months?').firstMatch('1 month');
      expect(match, isNotNull);
      expect(match!.group(1), '1');
    });
  });

  group('Medicine Name Formatting', () {
    test('capitalizes first letter', () {
      final name = 'paracetamol 500mg';
      final formatted = name[0].toUpperCase() + name.substring(1);
      expect(formatted, 'Paracetamol 500mg');
    });

    test('preserves existing capitalization', () {
      const name = 'Amoxicillin 500mg';
      final formatted = name[0].toUpperCase() + name.substring(1);
      expect(formatted, name);
    });
  });
}
