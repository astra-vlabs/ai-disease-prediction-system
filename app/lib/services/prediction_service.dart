import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';
import 'api_client.dart';
import 'ondevice_model.dart';

/// Runs predictions ON-DEVICE using the bundled trained model, so the app works
/// independently of the backend. When online, it additionally persists the
/// assessment to the API (best-effort) so it appears in history/reports — but a
/// prediction never *requires* the server.
class PredictionService {
  PredictionService(this._api);

  final ApiClient _api;
  final Map<String, OnDeviceModel> _models = {};
  Map<String, ConditionSpec> _conditions = {};
  bool _loaded = false;

  Map<String, ConditionSpec> get conditions => _conditions;
  bool get ready => _loaded;

  /// Loads bundled condition specs + on-device models. Always succeeds offline.
  Future<void> load() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/conditions.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    _conditions =
        data.map((k, v) => MapEntry(k, ConditionSpec.fromJson(v)));
    for (final key in _conditions.keys) {
      _models[key] = await OnDeviceModel.load(key);
    }
    _loaded = true;
  }

  OnDeviceModel model(String condition) => _models[condition]!;

  Map<String, dynamic> modelInfo() => {
        for (final e in _models.entries)
          e.key: {
            'model': e.value.modelName,
            'version': e.value.version,
            'accuracy': (e.value.metrics['accuracy'] as num).toDouble(),
            'recall': (e.value.metrics['recall'] as num).toDouble(),
          }
      };

  /// On-device prediction (+ optional backend persistence when a patient is given).
  Future<PredictionResult> predict(String condition, Map<String, num> inputs,
      {String? patientId, bool persist = true}) async {
    final spec = _conditions[condition]!;
    final result = _models[condition]!.predict(inputs, spec);

    if (persist && patientId != null && patientId.isNotEmpty) {
      try {
        // Persist to the server so it lands in history/reports; ignore failures
        // (offline) — the on-device result already stands.
        final saved = await _api.predict(condition, inputs,
            patientId: patientId, persist: true);
        return saved.assessmentId != null ? saved : result;
      } catch (_) {
        return result;
      }
    }
    return result;
  }
}
