// Plain data models mirroring the FastAPI contract.

class AppUser {
  final String id, username, fullName, role;
  AppUser(
      {required this.id,
      required this.username,
      required this.fullName,
      required this.role});

  bool get isAdmin => role == 'administrator';

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'],
        username: j['username'],
        fullName: j['full_name'] ?? j['username'],
        role: j['role'],
      );
}

/// A single input field's metadata, driven by the API /conditions endpoint.
class FieldSpec {
  final String name, label, kind, unit, help;
  final double? min, max;
  final Map<String, String>? options; // value -> label

  FieldSpec({
    required this.name,
    required this.label,
    required this.kind,
    required this.unit,
    required this.help,
    this.min,
    this.max,
    this.options,
  });

  bool get isCategorical => kind == 'categorical';

  factory FieldSpec.fromJson(Map<String, dynamic> j) => FieldSpec(
        name: j['name'],
        label: j['label'],
        kind: j['kind'],
        unit: j['unit'] ?? '',
        help: j['help'] ?? '',
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
        options: j['options'] == null
            ? null
            : (j['options'] as Map).map((k, v) => MapEntry(k.toString(), v.toString())),
      );
}

class ConditionSpec {
  final String key, title;
  final List<FieldSpec> fields;
  ConditionSpec({required this.key, required this.title, required this.fields});

  factory ConditionSpec.fromJson(Map<String, dynamic> j) => ConditionSpec(
        key: j['key'],
        title: j['title'],
        fields:
            (j['fields'] as List).map((f) => FieldSpec.fromJson(f)).toList(),
      );
}

class ContributingFactor {
  final String feature, label, value;
  final double impact;
  ContributingFactor(
      {required this.feature,
      required this.label,
      required this.value,
      required this.impact});

  factory ContributingFactor.fromJson(Map<String, dynamic> j) =>
      ContributingFactor(
        feature: j['feature'],
        label: j['label'],
        value: j['value'].toString(),
        impact: (j['impact'] as num).toDouble(),
      );
}

class PredictionResult {
  final String condition, title, riskLevel, recommendation, modelName, modelVersion;
  final double probability, threshold;
  final bool atRisk;
  final List<ContributingFactor> factors;
  final String? assessmentId;
  final DateTime timestamp;

  PredictionResult({
    required this.condition,
    required this.title,
    required this.riskLevel,
    required this.recommendation,
    required this.modelName,
    required this.modelVersion,
    required this.probability,
    required this.threshold,
    required this.atRisk,
    required this.factors,
    required this.timestamp,
    this.assessmentId,
  });

  factory PredictionResult.fromJson(Map<String, dynamic> j) => PredictionResult(
        condition: j['condition'],
        title: j['title'],
        riskLevel: j['risk_level'],
        recommendation: j['recommendation'],
        modelName: j['model_name'],
        modelVersion: j['model_version'],
        probability: (j['probability'] as num).toDouble(),
        threshold: (j['threshold'] as num).toDouble(),
        atRisk: j['at_risk'] == true,
        assessmentId: j['assessment_id'],
        factors: ((j['contributing_factors'] ?? []) as List)
            .map((f) => ContributingFactor.fromJson(f))
            .toList(),
        timestamp: DateTime.now(),
      );

  int get riskPercent => (probability * 100).round();
}

class Patient {
  final String id, reference, fullName;
  final String? sex, dateOfBirth;
  Patient(
      {required this.id,
      required this.reference,
      required this.fullName,
      this.sex,
      this.dateOfBirth});

  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
        id: j['id'],
        reference: j['reference'],
        fullName: j['full_name'],
        sex: j['sex'],
        dateOfBirth: j['date_of_birth'],
      );
}

class HistoryEntry {
  final String condition, riskLevel, createdAt;
  final double probability;
  final Map<String, dynamic> result;
  HistoryEntry(
      {required this.condition,
      required this.riskLevel,
      required this.createdAt,
      required this.probability,
      required this.result});

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        condition: j['condition'],
        riskLevel: j['risk_level'],
        createdAt: j['created_at'],
        probability: (j['probability'] as num).toDouble(),
        result: (j['result'] ?? {}) as Map<String, dynamic>,
      );
}

class AuditEntry {
  final String action, createdAt;
  final String? username, detail;
  AuditEntry(
      {required this.action,
      required this.createdAt,
      this.username,
      this.detail});
  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        action: j['action'],
        createdAt: j['created_at'],
        username: j['username'],
        detail: j['detail'],
      );
}
