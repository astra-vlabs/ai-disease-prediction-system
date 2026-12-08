import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';

/// Configure which AI-DP API server the app talks to: enter an address, test the
/// connection, and save it. Persisted, so a shipped build can be pointed at any
/// host without rebuilding. Screening still works on-device regardless.
class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ServerSettingsScreen()));

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  late final TextEditingController _url =
      TextEditingController(text: context.read<AppState>().api.baseUrl);
  bool _testing = false;
  bool _saving = false;
  bool? _ok;
  String? _message;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _ok = null;
      _message = null;
    });
    final result = await context.read<AppState>().api.testConnection(_url.text);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _ok = result.ok;
      _message = result.message;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final app = context.read<AppState>();
    final reachable = await app.setServerUrl(_url.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _ok = reachable;
      _message = reachable
          ? 'Saved and connected.'
          : 'Saved, but the server is not reachable right now.';
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(reachable
            ? 'Server address saved — connected.'
            : 'Server address saved (currently unreachable).')));
  }

  Future<void> _reset() async {
    final app = context.read<AppState>();
    await app.resetServerUrl();
    if (!mounted) return;
    setState(() {
      _url.text = app.api.baseUrl;
      _ok = null;
      _message = 'Reset to the default address.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Server settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Text('API server', style: t.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
                'Where this app finds patient records, reports and the assistant. '
                'Risk screening runs on-device and works even without a server.',
                style: t.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Server address',
                hintText: 'http://192.168.1.10:8000',
                prefixIcon: Icon(Icons.dns_outlined),
                helperText: 'Include the port. http:// is added if you omit it.',
                helperMaxLines: 2,
              ),
              onChanged: (_) => setState(() {
                _ok = null;
                _message = null;
              }),
            ),
            const SizedBox(height: AppSpacing.base),
            if (_message != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: (_ok == true ? AppColors.riskLow : AppColors.error)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(children: [
                  Icon(
                      _ok == true
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      size: 18,
                      color: _ok == true ? AppColors.riskLow : AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_message!,
                        style: t.textTheme.bodySmall?.copyWith(
                            color:
                                _ok == true ? AppColors.riskLow : AppColors.error)),
                  ),
                ]),
              ),
              const SizedBox(height: AppSpacing.base),
            ],
            OutlinedButton.icon(
              onPressed: _testing || _saving ? null : _test,
              icon: _testing
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.wifi_tethering),
              label: Text(_testing ? 'Testing…' : 'Test connection'),
            ),
            const SizedBox(height: AppSpacing.sm),
            ElevatedButton(
              onPressed: _testing || _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Save'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(
              onPressed: _testing || _saving ? null : _reset,
              icon: const Icon(Icons.restart_alt, size: 18),
              label: const Text('Reset to default'),
            ),
            const SizedBox(height: AppSpacing.lg),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(app.online ? Icons.cloud_done_outlined : Icons.cloud_off,
                        size: 18,
                        color: app.online ? AppColors.riskLow : AppColors.muted),
                    const SizedBox(width: 8),
                    Text(app.online ? 'Connected' : 'Not connected',
                        style: t.textTheme.titleMedium),
                  ]),
                  const SizedBox(height: AppSpacing.sm),
                  _row(t, 'Current', app.api.baseUrl),
                  _row(t, 'Default', ApiClient.defaultBase()),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            Text(
                'Tip: on a phone, use the computer\'s LAN address (e.g. '
                'http://192.168.1.10:8000), not localhost — localhost on a phone '
                'means the phone itself. On the Android emulator use '
                'http://10.0.2.2:8000.',
                style: t.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _row(ThemeData t, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 64,
                child: Text(k, style: t.textTheme.bodySmall)),
            Expanded(child: SelectableText(v, style: t.textTheme.bodyMedium)),
          ],
        ),
      );
}
