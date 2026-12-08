import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'patient_history_screen.dart';

/// Cross-patient recent activity feed; tap through to a patient's full record.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Map<String, dynamic>? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final s = await context.read<AppState>().api.stats();
      if (mounted) setState(() => _stats = s);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Text('Assessment history', style: t.textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.base),
            if (_loading)
              const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()))
            else if (_stats == null || (_stats!['recent'] as List).isEmpty)
              SoftCard(
                  child: Text('No assessments yet.',
                      style: t.textTheme.bodyMedium))
            else
              for (final r in (_stats!['recent'] as List))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SoftCard(
                    onTap: () {
                      final p = Patient(
                          id: r['patient_id'],
                          reference: r['reference'] ?? '',
                          fullName: r['full_name'] ?? 'Patient');
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PatientHistoryScreen(patient: p)));
                    },
                    child: Row(
                      children: [
                        Icon(
                            r['condition'] == 'heart'
                                ? Icons.favorite_outline
                                : Icons.water_drop_outlined,
                            color: AppColors.muted),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r['full_name'] ?? 'Patient',
                                  style: t.textTheme.titleMedium),
                              Text(
                                  r['condition'] == 'heart'
                                      ? 'Heart disease'
                                      : 'Diabetes',
                                  style: t.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        RiskBadge(level: r['risk_level']),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
