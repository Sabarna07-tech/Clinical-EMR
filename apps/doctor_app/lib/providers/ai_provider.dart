import 'package:flutter/foundation.dart';

import '../core/logger.dart';
import '../services/api_ai_repository.dart';

class AiProvider extends ChangeNotifier {
  AiProvider({ApiAiRepository? repository})
    : _repository = repository ?? ApiAiRepository();

  final ApiAiRepository _repository;

  bool _isLoading = false;
  String? _error;
  String? _clinicalSummary;
  List<String> _abnormalFlags = const <String>[];
  List<String> _recommendedNextSteps = const <String>[];

  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get clinicalSummary => _clinicalSummary;
  List<String> get abnormalFlags => _abnormalFlags;
  List<String> get recommendedNextSteps => _recommendedNextSteps;
  bool get hasResult =>
      (_clinicalSummary != null && _clinicalSummary!.trim().isNotEmpty) ||
      _abnormalFlags.isNotEmpty ||
      _recommendedNextSteps.isNotEmpty;

  Future<bool> generateClinicalSummary({
    required String patientId,
    required String clinicId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final data = await _repository.generateClinicalSummary(
        patientId: patientId,
        clinicId: clinicId,
      );

      _clinicalSummary = (data['clinical_summary'] ?? '').toString().trim();
      _abnormalFlags = _asStringList(data['abnormal_flags']);
      _recommendedNextSteps = _asStringList(data['recommended_next_steps']);

      AppLogger.i('API Success: AI provider summary state updated');
      return true;
    } catch (error, stackTrace) {
      _error = _normalizeError(error);
      AppLogger.e(
        'API Error: AI provider failed to generate summary',
        error,
        stackTrace,
      );
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clear() {
    _error = null;
    _clinicalSummary = null;
    _abnormalFlags = const <String>[];
    _recommendedNextSteps = const <String>[];
    notifyListeners();
  }

  List<String> _asStringList(dynamic value) {
    if (value is List) {
      return value
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
    }
    return const <String>[];
  }

  String _normalizeError(Object error) {
    final text = error.toString();
    const prefix = 'Exception: ';
    return text.startsWith(prefix) ? text.substring(prefix.length) : text;
  }
}
