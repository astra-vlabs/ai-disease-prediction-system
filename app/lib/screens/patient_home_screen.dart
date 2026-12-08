import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'condition_picker.dart';
import 'server_settings_screen.dart';

/// Patient-facing home: check my risk, my reports, and my practitioner.
class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({super.key});
  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await context.read<AppState>().loadPatientRecord();
    if (mounted) setState(() => _loading = false);
  }

  Patient get _asPatient {
    final rec = context.read<AppState>().patientRecord?['patient'];
    return Patient(
      id: context.read<AppState>().myPatientId ?? (rec?['id'] ?? ''),
      reference: rec?['reference'] ?? '',
      fullName: rec?['full_name'] ??
          context.read<AppState>().user?.fullName ?? 'Me',
      sex: rec?['sex'],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final t = Theme.of(context);
    final record = app.patientRecord;
    final history = (record?['history'] as List?) ?? [];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Welcome', style: t.textTheme.bodyMedium),
                      Text(app.user?.fullName ?? 'Patient',
                          style: t.textTheme.headlineMedium),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Options',
                  onSelected: (v) {
                    if (v == 'server') ServerSettingsScreen.open(context);
                    if (v == 'logout') app.logout();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'server',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.dns_outlined),
                        title: Text('Server settings'),
                      ),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(value: 'logout', child: Text('Sign out')),
                  ],
                ),
              ],
            ),
            if (record?['practitioner'] != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text('Your practitioner: ${record!['practitioner']}',
                    style: t.textTheme.bodySmall),
              ),
            const SizedBox(height: AppSpacing.lg),
            _CheckRiskCard(onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ConditionPicker(patient: _asPatient)));
              _load();
            }),
            const SizedBox(height: AppSpacing.lg),
            Text('My reports', style: t.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            if (_loading)
              const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: CircularProgressIndicator()))
            else if (history.isEmpty)
              SoftCard(
                  child: Text(
                      'No screenings yet. Tap "Check my risk" to get started.',
                      style: t.textTheme.bodyMedium))
            else
              for (final h in history.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SoftCard(
                    child: Row(
                      children: [
                        Icon(
                            h['condition'] == 'heart'
                                ? Icons.favorite_outline
                                : Icons.water_drop_outlined,
                            color: AppColors.muted),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  h['condition'] == 'heart'
                                      ? 'Heart disease'
                                      : 'Diabetes',
                                  style: t.textTheme.titleMedium),
                              Text(
                                  '${((h['probability'] as num) * 100).round()}% · '
                                  '${_fmt(h['created_at'])}',
                                  style: t.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        RiskBadge(level: h['risk_level']),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.all(AppSpacing.base),
              decoration: BoxDecoration(
                color: t.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: t.dividerColor),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline, size: 18, color: AppColors.muted),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                        'This is a screening aid, not a diagnosis. Your practitioner '
                        'reviews every result.',
                        style: t.textTheme.bodySmall)),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(String iso) {
    try {
      return DateFormat('d MMM yyyy, HH:mm')
          .format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }
}

class _CheckRiskCard extends StatelessWidget {
  const _CheckRiskCard({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(AppRadius.md),
      color: AppColors.primary,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              const Icon(Icons.health_and_safety_outlined,
                  color: Colors.white, size: 32),
              const SizedBox(width: AppSpacing.base),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Check my risk',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                    Text('Screen yourself for diabetes or heart disease',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: Colors.white70)),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
