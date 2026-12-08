import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Offline tolerance: caches auth, condition specs, and queues assessments made
/// while offline so they sync when connectivity returns (blueprint §9).
class LocalCache {
  static const _kToken = 'auth_token';
  static const _kUser = 'auth_user';
  static const _kConditions = 'cache_conditions';
  static const _kQueue = 'offline_queue';
  static const _kTheme = 'theme_mode';
  static const _kBaseUrl = 'api_base_url';

  Future<SharedPreferences> get _p async => SharedPreferences.getInstance();

  Future<void> saveSession(String token, Map<String, dynamic> user) async {
    final p = await _p;
    await p.setString(_kToken, token);
    await p.setString(_kUser, jsonEncode(user));
  }

  Future<Map<String, dynamic>?> loadSession() async {
    final p = await _p;
    final token = p.getString(_kToken);
    final user = p.getString(_kUser);
    if (token == null || user == null) return null;
    return {'token': token, 'user': jsonDecode(user)};
  }

  Future<void> clearSession() async {
    final p = await _p;
    await p.remove(_kToken);
    await p.remove(_kUser);
  }

  Future<void> cacheConditions(String raw) async =>
      (await _p).setString(_kConditions, raw);

  Future<String?> cachedConditions() async =>
      (await _p).getString(_kConditions);

  Future<void> setThemeMode(String mode) async =>
      (await _p).setString(_kTheme, mode);

  Future<String?> themeMode() async => (await _p).getString(_kTheme);

  /// User-configured API server address (Server settings). Null = use the default.
  Future<void> setBaseUrl(String url) async =>
      (await _p).setString(_kBaseUrl, url);

  Future<String?> baseUrl() async => (await _p).getString(_kBaseUrl);

  Future<void> clearBaseUrl() async => (await _p).remove(_kBaseUrl);

  // --- offline assessment queue ---
  Future<void> enqueue(Map<String, dynamic> job) async {
    final p = await _p;
    final list = jsonDecode(p.getString(_kQueue) ?? '[]') as List;
    list.add(job);
    await p.setString(_kQueue, jsonEncode(list));
  }

  Future<List<Map<String, dynamic>>> queued() async {
    final p = await _p;
    final list = jsonDecode(p.getString(_kQueue) ?? '[]') as List;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> clearQueue() async => (await _p).remove(_kQueue);
}
