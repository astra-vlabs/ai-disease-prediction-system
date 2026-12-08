import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_client.dart';
import '../services/local_cache.dart';
import '../services/prediction_service.dart';

/// Central app state (auth, condition specs, connectivity, theme). Predictions run
/// on-device via [prediction]; the backend is optional (persistence, accounts, chat).
class AppState extends ChangeNotifier {
  AppState({ApiClient? api, LocalCache? cache})
      : api = api ?? ApiClient(),
        cache = cache ?? LocalCache() {
    prediction = PredictionService(this.api);
  }

  final ApiClient api;
  final LocalCache cache;
  late final PredictionService prediction;

  AppUser? user;
  Map<String, ConditionSpec> conditions = {};
  bool online = true;
  bool _booted = false;
  ThemeMode themeMode = ThemeMode.system;

  // Patient-role context (their own linked record).
  String? myPatientId;
  Map<String, dynamic>? patientRecord;

  // True when signed in without the backend (on-device screening + assistant only).
  bool offlineMode = false;

  bool get isAuthenticated => user != null;
  bool get isPatient => user?.role == 'patient';

  Future<void> boot() async {
    if (_booted) return;
    _booted = true;
    final tm = await cache.themeMode();
    if (tm == 'light') themeMode = ThemeMode.light;
    if (tm == 'dark') themeMode = ThemeMode.dark;

    // Apply the user's saved server address before any network call.
    final savedUrl = await cache.baseUrl();
    if (savedUrl != null && savedUrl.isNotEmpty) api.baseUrl = savedUrl;

    // On-device models + form specs load from bundled assets — no backend needed.
    await loadConditions();

    final session = await cache.loadSession();
    if (session != null) {
      api.token = session['token'];
      user = AppUser.fromJson(session['user']);
    }
    online = await api.ping();
    if (isPatient && online) await loadPatientRecord();
    notifyListeners();
  }

  Future<void> loadPatientRecord() async {
    try {
      patientRecord = await api.myPatientRecord();
      myPatientId = patientRecord?['patient']?['id'];
      notifyListeners();
    } catch (_) {/* offline — patient can still self-assess locally */}
  }

  Future<void> registerPatient(Map<String, dynamic> body) async {
    final data = await api.registerPatient(body);
    user = AppUser.fromJson(data['user']);
    myPatientId = data['patient_id'];
    await cache.saveSession(data['token'], data['user']);
    online = true;
    await loadPatientRecord();
    notifyListeners();
  }

  Future<void> loadConditions() async {
    // Source of truth is the bundled asset, so the form + prediction always work.
    await prediction.load();
    conditions = prediction.conditions;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    final data = await api.login(username, password);
    user = AppUser.fromJson(data['user']);
    await cache.saveSession(data['token'], data['user']);
    online = true;
    if (isPatient) await loadPatientRecord();
    notifyListeners();
  }

  /// Persist a new API server address and re-check connectivity against it.
  Future<bool> setServerUrl(String url) async {
    final normalized = ApiClient.normalizeUrl(url);
    api.baseUrl = normalized;
    await cache.setBaseUrl(normalized);
    online = await api.ping();
    notifyListeners();
    return online;
  }

  /// Restore the built-in default server address.
  Future<void> resetServerUrl() async {
    api.baseUrl = ApiClient.defaultBase();
    await cache.clearBaseUrl();
    online = await api.ping();
    notifyListeners();
  }

  /// Sign in without the backend — enables on-device screening and the assistant.
  /// Server-only features (patient accounts, reports, admin) stay disabled.
  void continueOffline({String name = 'Practitioner'}) {
    user = AppUser(
        id: 'offline', username: 'offline', fullName: name, role: 'practitioner');
    offlineMode = true;
    online = false;
    notifyListeners();
  }

  Future<void> logout() async {
    user = null;
    api.token = null;
    myPatientId = null;
    patientRecord = null;
    offlineMode = false;
    await cache.clearSession();
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    await cache.setThemeMode(
        mode == ThemeMode.light ? 'light' : mode == ThemeMode.dark ? 'dark' : 'system');
    notifyListeners();
  }

  Future<bool> refreshConnectivity() async {
    online = await api.ping();
    if (online) await syncQueue();
    notifyListeners();
    return online;
  }

  /// Drains assessments captured while offline once connectivity returns.
  Future<int> syncQueue() async {
    final jobs = await cache.queued();
    if (jobs.isEmpty) return 0;
    var synced = 0;
    for (final job in jobs) {
      try {
        await api.predict(
          job['condition'] as String,
          (job['inputs'] as Map).map((k, v) => MapEntry(k as String, v as num)),
          patientId: job['patient_id'] as String?,
        );
        synced++;
      } catch (_) {
        // Still offline / server error — keep the queue for the next attempt.
        return synced;
      }
    }
    await cache.clearQueue();
    return synced;
  }
}
