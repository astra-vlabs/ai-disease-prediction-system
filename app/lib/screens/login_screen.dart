import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../services/biometric.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import 'patient_register_screen.dart';
import 'server_settings_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _bio = Biometric();
  bool _busy = false;
  bool _obscure = true;
  bool _bioAvailable = false;
  bool _serverUnreachable = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bio.isAvailable.then(
      (v) => mounted ? setState(() => _bioAvailable = v) : null,
    );
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _serverUnreachable = false;
    });
    try {
      await context.read<AppState>().login(_user.text.trim(), _pass.text);
    } on ApiException catch (e) {
      // Server responded (e.g. wrong credentials) — it IS reachable.
      setState(() => _error = e.message);
    } catch (_) {
      setState(() {
        _error =
            'Cannot reach the server. You can continue offline to screen '
            'patients on-device.';
        _serverUnreachable = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _biometricLogin() async {
    final app = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await _bio.authenticate();
    if (!ok) return;
    // Biometric unlocks a previously-saved session; otherwise fall back to form.
    final session = await app.cache.loadSession();
    if (session != null) {
      app.api.token = session['token'];
      await app.boot();
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Sign in once with your password to enable biometrics.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 64,
                          width: 64,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                          ),
                          child: const Icon(
                            Icons.favorite_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Server settings',
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => ServerSettingsScreen.open(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('AI-DP', style: t.textTheme.displaySmall),
                    const SizedBox(height: 4),
                    Text(
                      'Early screening for diabetes & heart disease',
                      style: t.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (_error != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: AppColors.error,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.base),
                    ],
                    TextFormField(
                      controller: _user,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Enter your username'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _pass,
                      obscureText: _obscure,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Enter your password'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ElevatedButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Sign in'),
                    ),
                    if (_bioAvailable) ...[
                      const SizedBox(height: AppSpacing.md),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _biometricLogin,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Use biometrics'),
                      ),
                    ],
                    if (_serverUnreachable) ...[
                      const SizedBox(height: AppSpacing.md),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).cardColor,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                        ),
                        onPressed: () async {
                          await ServerSettingsScreen.open(context);
                          if (context.mounted) {
                            setState(() {
                              _serverUnreachable = false;
                              _error = null;
                            });
                          }
                        },
                        icon: const Icon(Icons.dns_outlined),
                        label: const Text('Set server address'),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: () =>
                            context.read<AppState>().continueOffline(),
                        icon: const Icon(Icons.cloud_off),
                        label: const Text('Continue offline (on-device)'),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.base),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Are you a patient?',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PatientRegisterScreen(),
                            ),
                          ),
                          child: const Text('Register here'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.base),
                    const _DemoHint(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoHint extends StatelessWidget {
  const _DemoHint();

  @override
  Widget build(BuildContext context) {
    // Pilot-account hint intentionally hidden. Restore the column here to show
    // demo credentials during testing.
    return const SizedBox.shrink();
  }
}
