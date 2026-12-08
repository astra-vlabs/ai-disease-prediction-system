import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';

/// On-device inference — runs the trained model bundled as a JSON asset, so the app
/// predicts WITHOUT the backend. Replays the exact fitted preprocessing + model the
/// server uses (verified bit-for-bit by ml/export_ondevice.py and a Flutter parity
/// test), preserving train/predict parity.
class OnDeviceModel {
  OnDeviceModel._(this._art);

  final Map<String, dynamic> _art;

  String get condition => _art['condition'];
  String get title => _art['title'];
  String get modelName => _art['model_name'];
  String get version => _art['version'];
  double get threshold => (_art['threshold'] as num).toDouble();
  Map<String, dynamic> get metrics =>
      (_art['test_metrics'] as Map).cast<String, dynamic>();

  static Future<OnDeviceModel> load(String condition) async {
    final raw = await rootBundle.loadString('assets/models/$condition.json');
    return OnDeviceModel._(jsonDecode(raw) as Map<String, dynamic>);
  }

  // ---- feature engineering: must mirror ml/preprocess.py `_engineer` exactly ----
  Map<String, double?> _engineer(Map<String, num?> raw) {
    double? g(String k) => raw[k]?.toDouble();
    final out = <String, double?>{};
    raw.forEach((k, v) => out[k] = v?.toDouble());
    final keys = raw.keys.toSet();
    if (keys.containsAll(['Glucose', 'BMI'])) {
      out['glucose_bmi'] = _mul(g('Glucose'), g('BMI'), 1000);
    }
    if (keys.containsAll(['Glucose', 'Age'])) {
      out['glucose_age'] = _mul(g('Glucose'), g('Age'), 1000);
    }
    if (keys.containsAll(['Insulin', 'Glucose'])) {
      final ins = g('Insulin'), glu = g('Glucose');
      out['insulin_glucose'] =
          (ins == null || glu == null) ? null : ins / (glu + 1.0);
    }
    if (keys.contains('BMI')) {
      // Matches pandas `(BMI >= 30).astype(float)`: NaN/null compares False -> 0.0.
      final b = g('BMI');
      out['obese'] = (b != null && b >= 30) ? 1.0 : 0.0;
    }
    if (keys.contains('Glucose')) {
      final gl = g('Glucose');
      out['hyperglycemic'] = (gl != null && gl >= 140) ? 1.0 : 0.0;
    }
    if (keys.containsAll(['age', 'thalach'])) {
      final a = g('age'), th = g('thalach');
      out['hr_reserve'] = (a == null || th == null) ? null : (220 - a) - th;
    }
    if (keys.containsAll(['oldpeak', 'age'])) {
      out['oldpeak_age'] = _mul(g('oldpeak'), g('age'), 100);
    }
    return out;
  }

  double? _mul(double? a, double? b, double div) =>
      (a == null || b == null) ? null : a * b / div;

  /// Builds the transformed feature vector (scaled numeric ++ one-hot categorical).
  Float32List _transform(Map<String, num?> raw) {
    final eng = _engineer(raw);
    final numCols = (_art['numeric_cols'] as List).cast<String>();
    final median = (_art['numeric_median'] as List).cast<num>();
    final mean = (_art['numeric_mean'] as List).cast<num>();
    final scale = (_art['numeric_scale'] as List).cast<num>();
    final catCols = (_art['categorical_cols'] as List).cast<String>();
    final cat = (_art['categorical'] as Map).cast<String, dynamic>();

    final values = <double>[];
    for (var i = 0; i < numCols.length; i++) {
      var v = eng[numCols[i]];
      if (v == null || v.isNaN) v = median[i].toDouble();
      values.add((v - mean[i]) / scale[i]);
    }
    for (final col in catCols) {
      final spec = cat[col] as Map;
      num? rawV = raw[col];
      if (rawV == null || (rawV is double && rawV.isNaN)) {
        rawV = spec['impute'] as num;
      }
      for (final c in (spec['categories'] as List)) {
        values.add((c as num) == rawV ? 1.0 : 0.0);
      }
    }
    // Float32List truncates to float32 — matches sklearn's internal tree dtype.
    return Float32List.fromList(values);
  }

  /// Raw probability of the positive class — exposed for parity testing.
  double probability(Map<String, num?> raw) => _proba(raw);

  double _proba(Map<String, num?> raw) {
    final x = _transform(raw);
    final model = _art['model'] as Map;
    if (model['type'] == 'logistic') {
      final coef = (model['coef'] as List).cast<num>();
      var z = (model['intercept'] as num).toDouble();
      for (var i = 0; i < coef.length; i++) {
        z += coef[i] * x[i];
      }
      return 1.0 / (1.0 + math.exp(-z));
    }
    if (model['type'] == 'random_forest') {
      final trees = model['trees'] as List;
      var total = 0.0;
      for (final t in trees) {
        final l = t['l'] as List, r = t['r'] as List;
        final f = t['f'] as List, th = t['t'] as List, p = t['p'] as List;
        var node = 0;
        while ((l[node] as int) != -1) {
          node = x[f[node] as int] <= (th[node] as num)
              ? l[node] as int
              : r[node] as int;
        }
        total += (p[node] as num).toDouble();
      }
      return total / trees.length;
    }
    throw StateError('Unknown model type ${model['type']}');
  }

  /// Occlusion-based contributing factors — mirrors api/predictor.py.
  List<ContributingFactor> _factors(
      Map<String, num?> raw, double baseProb, ConditionSpec spec) {
    final baseline = (_art['baseline'] as Map).cast<String, dynamic>();
    final out = <ContributingFactor>[];
    for (final field in spec.fields) {
      final probe = Map<String, num?>.from(raw);
      probe[field.name] = (baseline[field.name] as num);
      final delta = baseProb - _proba(probe);
      if (delta > 0.001) {
        final String value;
        if (field.isCategorical && field.options != null) {
          value = field.options![raw[field.name]!.toInt().toString()] ??
              raw[field.name].toString();
        } else {
          final u = field.unit.isEmpty ? '' : ' ${field.unit}';
          value = '${_num(raw[field.name])}$u';
        }
        out.add(ContributingFactor(
            feature: field.name,
            label: field.label,
            value: value,
            impact: double.parse(delta.toStringAsFixed(4))));
      }
    }
    out.sort((a, b) => b.impact.compareTo(a.impact));
    return out.take(4).toList();
  }

  String _num(num? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  /// Full prediction result, matching the API's response shape.
  PredictionResult predict(Map<String, num> inputs, ConditionSpec spec) {
    final raw = inputs.map((k, v) => MapEntry(k, v as num?));
    final prob = _proba(raw);
    final level = prob < 0.34 ? 'low' : (prob < 0.67 ? 'moderate' : 'high');
    final atRisk = prob >= threshold;
    return PredictionResult(
      condition: condition,
      title: title,
      probability: double.parse(prob.toStringAsFixed(4)),
      atRisk: atRisk,
      riskLevel: level,
      threshold: threshold,
      modelName: modelName,
      modelVersion: version,
      recommendation: _recommend(title, level),
      factors: _factors(raw, prob, spec),
      timestamp: DateTime.now(),
    );
  }

  static String _recommend(String title, String level) {
    final t = title.toLowerCase();
    if (level == 'high') {
      return 'High $t risk. Prioritise a clinical review and confirmatory testing; '
          'discuss immediate lifestyle and, if indicated, pharmacological management '
          'with the patient.';
    }
    if (level == 'moderate') {
      return 'Moderate $t risk. Arrange follow-up testing, reinforce diet and '
          'activity guidance, and schedule a review within a few weeks.';
    }
    return 'Low $t risk. Continue routine screening and general preventive advice; '
        'no urgent action indicated by this assessment.';
  }
}
