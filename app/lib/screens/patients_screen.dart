import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'condition_picker.dart';
import 'patient_history_screen.dart';

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key, this.startAssessment = false});

  /// When true, tapping a patient jumps straight into a new assessment
  /// (used by the dashboard's "New assessment" CTA).
  final bool startAssessment;

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  List<Patient> _patients = [];
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await context.read<AppState>().api.patients();
      if (mounted) setState(() => _patients = p);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createPatient() async {
    final created = await showModalBottomSheet<Patient>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (_) => const _NewPatientSheet(),
    );
    if (created != null) {
      await _load();
      if (mounted && widget.startAssessment) _openAssessment(created);
    }
  }

  void _onTapPatient(Patient p) {
    if (widget.startAssessment) {
      _openAssessment(p);
    } else {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PatientHistoryScreen(patient: p)));
    }
  }

  void _openAssessment(Patient p) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ConditionPicker(patient: p)));
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _patients
        .where((p) =>
            _query.isEmpty ||
            p.fullName.toLowerCase().contains(_query.toLowerCase()) ||
            p.reference.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: widget.startAssessment
          ? AppBar(title: const Text('Choose patient'))
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createPatient,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('New patient'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.base, AppSpacing.base, AppSpacing.base, AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                        widget.startAssessment ? 'Select a patient' : 'Patients',
                        style: Theme.of(context).textTheme.headlineMedium),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                    hintText: 'Search name or reference',
                    prefixIcon: Icon(Icons.search)),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Could not load patients',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            TextButton(onPressed: _load, child: const Text('Retry')),
                          ],
                        ))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: filtered.isEmpty
                              ? ListView(children: [
                                  const SizedBox(height: 80),
                                  Center(
                                      child: Text('No patients yet',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium)),
                                ])
                              : ListView.separated(
                                  padding: const EdgeInsets.all(AppSpacing.base),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, i) =>
                                      const SizedBox(height: AppSpacing.sm),
                                  itemBuilder: (_, i) {
                                    final p = filtered[i];
                                    return SoftCard(
                                      onTap: () => _onTapPatient(p),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: AppColors.primary
                                                .withValues(alpha: 0.12),
                                            child: Text(
                                                p.fullName.isNotEmpty
                                                    ? p.fullName[0].toUpperCase()
                                                    : '?',
                                                style: const TextStyle(
                                                    color: AppColors.primary,
                                                    fontWeight: FontWeight.w700)),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(p.fullName,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleMedium),
                                                Text(
                                                    '${p.reference}'
                                                    '${p.sex != null ? ' · ${p.sex}' : ''}',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                              widget.startAssessment
                                                  ? Icons.arrow_forward
                                                  : Icons.chevron_right,
                                              color: AppColors.muted),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewPatientSheet extends StatefulWidget {
  const _NewPatientSheet();
  @override
  State<_NewPatientSheet> createState() => _NewPatientSheetState();
}

class _NewPatientSheetState extends State<_NewPatientSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _ref = TextEditingController();
  final _accUser = TextEditingController();
  final _accPass = TextEditingController();
  String _sex = 'F';
  bool _createAccount = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _ref.dispose();
    _accUser.dispose();
    _accPass.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final p = await context.read<AppState>().api.createPatient({
        'full_name': _name.text.trim(),
        'reference': _ref.text.trim().isEmpty ? null : _ref.text.trim(),
        'sex': _sex,
        'create_account': _createAccount,
        'account_username': _createAccount ? _accUser.text.trim() : null,
        'account_password': _createAccount ? _accPass.text : null,
      });
      if (mounted) Navigator.of(context).pop(p);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New patient',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.base),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _ref,
              decoration: const InputDecoration(
                  labelText: 'Reference (optional)',
                  hintText: 'Auto-generated if blank'),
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
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Create a patient login'),
              subtitle: const Text(
                  'Lets the patient self-assess; reports route back to you'),
              value: _createAccount,
              activeThumbColor: AppColors.primary,
              onChanged: (v) => setState(() => _createAccount = v),
            ),
            if (_createAccount) ...[
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _accUser,
                decoration: const InputDecoration(labelText: 'Login username'),
                validator: (v) => _createAccount && (v == null || v.trim().isEmpty)
                    ? 'Required'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _accPass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Temporary password'),
                validator: (v) => _createAccount && (v == null || v.length < 6)
                    ? 'Min 6 characters'
                    : null,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Create patient'),
            ),
          ],
        ),
      ),
    );
  }
}
