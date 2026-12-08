import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_client.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';

/// Patient self-registration under a chosen practitioner. Their assessments are
/// routed to that practitioner's reports inbox.
class PatientRegisterScreen extends StatefulWidget {
  const PatientRegisterScreen({super.key});
  @override
  State<PatientRegisterScreen> createState() => _PatientRegisterScreenState();
}

class _PatientRegisterScreenState extends State<PatientRegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  String _sex = 'F';
  List<Map<String, dynamic>> _practitioners = [];
  String? _practitionerId;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPractitioners();
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadPractitioners() async {
    try {
      final p = await context.read<AppState>().api.practitioners();
      if (mounted) {
        setState(() {
          _practitioners = p;
          _practitionerId = p.isNotEmpty ? p.first['id'] : null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not reach the server to load practitioners.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _register() async {
    if (!_form.currentState!.validate() || _practitionerId == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AppState>().registerPatient({
        'full_name': _name.text.trim(),
        'username': _username.text.trim(),
        'password': _password.text,
        'practitioner_id': _practitionerId,
        'sex': _sex,
      });
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Registration failed. Check your connection.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Register as a patient')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Create your account',
                          style: t.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text('Your screening reports go to the practitioner you '
                          'choose below.', style: t.textTheme.bodyMedium),
                      const SizedBox(height: AppSpacing.lg),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Text(_error!,
                              style: t.textTheme.bodySmall
                                  ?.copyWith(color: AppColors.error)),
                        ),
                        const SizedBox(height: AppSpacing.base),
                      ],
                      TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(labelText: 'Full name'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: _practitionerId,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Your practitioner'),
                        items: _practitioners
                            .map((p) => DropdownMenuItem(
                                value: p['id'] as String,
                                child: Text(p['full_name'] ?? p['username'])))
                            .toList(),
                        onChanged: (v) => setState(() => _practitionerId = v),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'F', label: Text('Female')),
                          ButtonSegment(value: 'M', label: Text('Male')),
                        ],
                        selected: {_sex},
                        onSelectionChanged: (s) => setState(() => _sex = s.first),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _username,
                        decoration: const InputDecoration(labelText: 'Username'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration:
                            const InputDecoration(labelText: 'Password'),
                        validator: (v) =>
                            (v == null || v.length < 6) ? 'Min 6 characters' : null,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      ElevatedButton(
                        onPressed: _busy || _practitioners.isEmpty ? null : _register,
                        child: _busy
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Text('Create account'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
