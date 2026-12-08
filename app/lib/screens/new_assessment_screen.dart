import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import 'result_screen.dart';

/// Structured assessment form with inline validation and save-and-resume.
class NewAssessmentScreen extends StatefulWidget {
  const NewAssessmentScreen(
      {super.key, required this.patient, required this.condition});
  final Patient patient;
  final ConditionSpec condition;

  @override
  State<NewAssessmentScreen> createState() => _NewAssessmentScreenState();
}

class _NewAssessmentScreenState extends State<NewAssessmentScreen> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _numControllers = {};
  final Map<String, int> _catValues = {};
  bool _busy = false;

  String get _draftKey => 'draft_${widget.patient.id}_${widget.condition.key}';

  @override
  void initState() {
    super.initState();
    for (final f in widget.condition.fields) {
      if (f.isCategorical) {
        _catValues[f.name] = int.parse(f.options!.keys.first);
      } else {
        _numControllers[f.name] = TextEditingController();
      }
    }
    _restoreDraft();
  }

  @override
  void dispose() {
    for (final c in _numControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_draftKey);
    if (raw == null) return;
    final draft = jsonDecode(raw) as Map<String, dynamic>;
    draft.forEach((k, v) {
      if (_numControllers.containsKey(k)) {
        _numControllers[k]!.text = v.toString();
      } else if (_catValues.containsKey(k)) {
        _catValues[k] = (v as num).toInt();
      }
    });
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Restored a saved draft')));
    }
  }

  Map<String, num>? _collect({bool requireValid = true}) {
    final inputs = <String, num>{};
    for (final f in widget.condition.fields) {
      if (f.isCategorical) {
        inputs[f.name] = _catValues[f.name]!;
      } else {
        final text = _numControllers[f.name]!.text.trim();
        if (text.isEmpty) {
          if (requireValid) return null;
          continue;
        }
        final v = double.tryParse(text);
        if (v == null) return null;
        inputs[f.name] = v;
      }
    }
    return inputs;
  }

  Future<void> _saveDraft() async {
    final inputs = _collect(requireValid: false) ?? {};
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_draftKey, jsonEncode(inputs));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Draft saved — resume anytime')));
    }
  }

  Future<void> _clearDraft() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_draftKey);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final inputs = _collect();
    if (inputs == null) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    try {
      // Runs on-device — works with or without the backend.
      final result = await app.prediction.predict(
          widget.condition.key, inputs, patientId: widget.patient.id);
      await _clearDraft();
      if (mounted) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(
            builder: (_) =>
                ResultScreen(result: result, patient: widget.patient)));
      }
    } catch (e) {
      _snack('Prediction failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.condition.title} assessment'),
        actions: [
          TextButton.icon(
            onPressed: _saveDraft,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.base),
            children: [
              Text('Patient: ${widget.patient.fullName}',
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.base),
              for (final f in widget.condition.fields) _fieldWidget(f),
              const SizedBox(height: AppSpacing.sm),
              ElevatedButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Run prediction'),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldWidget(FieldSpec f) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.base),
      child: f.isCategorical ? _categorical(f) : _numeric(f),
    );
  }

  Widget _numeric(FieldSpec f) {
    final label = f.unit.isEmpty ? f.label : '${f.label} (${f.unit})';
    return TextFormField(
      controller: _numControllers[f.name],
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      decoration: InputDecoration(
        labelText: label,
        helperText: f.help.isEmpty ? null : f.help,
        helperMaxLines: 2,
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return 'Required';
        final d = double.tryParse(v.trim());
        if (d == null) return 'Enter a number';
        if (f.min != null && d < f.min!) {
          return 'Must be ≥ ${f.min!.toStringAsFixed(0)}';
        }
        if (f.max != null && d > f.max!) {
          return 'Must be ≤ ${f.max!.toStringAsFixed(0)}';
        }
        return null;
      },
    );
  }

  Widget _categorical(FieldSpec f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(f.label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurface)),
        ),
        DropdownButtonFormField<int>(
          initialValue: _catValues[f.name],
          isExpanded: true,
          decoration:
              InputDecoration(helperText: f.help.isEmpty ? null : f.help),
          items: f.options!.entries
              .map((e) => DropdownMenuItem(
                  value: int.parse(e.key), child: Text(e.value)))
              .toList(),
          onChanged: (v) => setState(() => _catValues[f.name] = v!),
        ),
      ],
    );
  }
}
