import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

/// Thin HTTP client for the FastAPI gateway. Holds no business logic.
///
/// [baseUrl] is mutable and persisted by the app (Server settings), so a deployed
/// build can be pointed at any host without rebuilding.
class ApiClient {
  ApiClient({String? baseUrl}) : baseUrl = normalizeUrl(baseUrl ?? defaultBase());

  String baseUrl;
  String? token;

  /// Compile-time / platform default, used until the user saves their own.
  /// Emulators and desktops reach a locally-run API differently.
  static String defaultBase() {
    const override = String.fromEnvironment('API_BASE');
    if (override.isNotEmpty) return override;
    if (kIsWeb) return 'http://localhost:8000';
    try {
      if (Platform.isAndroid) return 'http://10.0.2.2:8000'; // Android emulator host
    } catch (_) {}
    return 'http://localhost:8000';
  }

  /// Tidies user input: adds a scheme if missing, drops a trailing slash.
  static String normalizeUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return url;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  Future<dynamic> _decode(http.Response r) async {
    final body = r.body.isEmpty ? {} : jsonDecode(r.body);
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final detail = body is Map ? (body['detail']?.toString() ?? r.body) : r.body;
    throw ApiException(r.statusCode, detail);
  }

  Future<bool> ping({String? url}) async {
    try {
      final target = Uri.parse('${url == null ? baseUrl : normalizeUrl(url)}/health');
      final r = await http.get(target).timeout(const Duration(seconds: 5));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Probes a candidate server for the Server-settings screen. Returns a
  /// human-readable outcome instead of a bare bool so the UI can explain failures.
  Future<({bool ok, String message})> testConnection(String url) async {
    final target = normalizeUrl(url);
    if (target.isEmpty) return (ok: false, message: 'Enter a server address.');
    Uri uri;
    try {
      uri = Uri.parse('$target/health');
      if (uri.host.isEmpty) throw const FormatException();
    } catch (_) {
      return (ok: false, message: 'That does not look like a valid address.');
    }
    try {
      final r = await http.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) {
        return (ok: false, message: 'Server replied ${r.statusCode} — is this AI-DP?');
      }
      final body = jsonDecode(r.body);
      if (body is Map && body['status'] == 'ok') {
        final models = (body['models'] as Map?)?.keys.join(', ') ?? '';
        return (ok: true, message: 'Connected. Models: $models');
      }
      return (ok: false, message: 'Reachable, but not an AI-DP server.');
    } on TimeoutException {
      return (ok: false, message: 'Timed out. Check the address and that the server is running.');
    } catch (e) {
      return (ok: false, message: 'Could not reach $target');
    }
  }

  Future<Map<String, dynamic>> login(String username, String password) async {
    final r = await http.post(_u('/auth/login'),
        headers: _headers,
        body: jsonEncode({'username': username, 'password': password}));
    final data = await _decode(r) as Map<String, dynamic>;
    token = data['token'];
    return data;
  }

  Future<Map<String, ConditionSpec>> conditions() async {
    final r = await http.get(_u('/conditions'), headers: _headers);
    final data = await _decode(r) as Map<String, dynamic>;
    return data.map((k, v) => MapEntry(k, ConditionSpec.fromJson(v)));
  }

  Future<PredictionResult> predict(String condition, Map<String, num> inputs,
      {String? patientId, bool persist = true}) async {
    final r = await http.post(_u('/predict'),
        headers: _headers,
        body: jsonEncode({
          'condition': condition,
          'inputs': inputs,
          'patient_id': patientId,
          'persist': persist,
        }));
    return PredictionResult.fromJson(await _decode(r) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> stats() async {
    final r = await http.get(_u('/stats'), headers: _headers);
    return await _decode(r) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> practitioners() async {
    final r = await http.get(_u('/practitioners'), headers: _headers);
    return ((await _decode(r)) as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> registerPatient(Map<String, dynamic> body) async {
    final r = await http.post(_u('/auth/register_patient'),
        headers: _headers, body: jsonEncode(body));
    final data = await _decode(r) as Map<String, dynamic>;
    token = data['token'];
    return data;
  }

  Future<Map<String, dynamic>> myPatientRecord() async {
    final r = await http.get(_u('/me/patient'), headers: _headers);
    return await _decode(r) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> reportsInbox() async {
    final r = await http.get(_u('/reports/inbox'), headers: _headers);
    return ((await _decode(r)) as List).cast<Map<String, dynamic>>();
  }

  Future<List<Patient>> patients() async {
    final r = await http.get(_u('/patients'), headers: _headers);
    return ((await _decode(r)) as List).map((p) => Patient.fromJson(p)).toList();
  }

  Future<Patient> createPatient(Map<String, dynamic> body) async {
    final r = await http.post(_u('/patients'),
        headers: _headers, body: jsonEncode(body));
    final data = await _decode(r) as Map<String, dynamic>;
    return Patient(
        id: data['id'],
        reference: data['reference'],
        fullName: body['full_name']);
  }

  Future<Map<String, dynamic>> patientHistory(String patientId) async {
    final r =
        await http.get(_u('/patients/$patientId/history'), headers: _headers);
    return await _decode(r) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> adminUsers() async {
    final r = await http.get(_u('/admin/users'), headers: _headers);
    return ((await _decode(r)) as List).cast<Map<String, dynamic>>();
  }

  Future<void> createUser(Map<String, dynamic> body) async {
    final r = await http.post(_u('/admin/users'),
        headers: _headers, body: jsonEncode(body));
    await _decode(r);
  }

  Future<void> deactivateUser(String userId) async {
    final r = await http.post(_u('/admin/users/$userId/deactivate'),
        headers: _headers);
    await _decode(r);
  }

  Future<List<AuditEntry>> logs() async {
    final r = await http.get(_u('/admin/logs'), headers: _headers);
    return ((await _decode(r)) as List)
        .map((e) => AuditEntry.fromJson(e))
        .toList();
  }
}
