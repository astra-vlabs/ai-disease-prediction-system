import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'condition_picker.dart';
import 'patients_screen.dart';
import 'server_settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  String? _error;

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
    // Offline: skip the backend call; the dashboard shows on-device info instead.
    if (context.read<AppState>().offlineMode) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final s = await context.read<AppState>().api.stats();
      if (mounted) setState(() => _stats = s);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final t = Theme.of(context);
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
                      Text(_greeting(), style: t.textTheme.bodyMedium),
                      Text(app.user?.fullName ?? 'Practitioner',
                          style: t.textTheme.headlineMedium),
                    ],
                  ),
                ),
                _ProfileMenu(),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _NewAssessmentCard(),
            const SizedBox(height: AppSpacing.lg),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (app.offlineMode)
              _offlinePanel(t, app)
            else if (_error != null || _stats == null)
              SoftCard(
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: AppColors.muted),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Could not load stats.\n$_error',
                      style: t.textTheme.bodySmall)),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ]),
              )
            else ...[
              _statsGrid(),
              const SizedBox(height: AppSpacing.lg),
              _riskChart(),
              const SizedBox(height: AppSpacing.lg),
              Text('Recent activity', style: t.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              _recent(),
            ],
          ],
        ),
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    final part = h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    return part;
  }

  Widget _offlinePanel(ThemeData t, AppState app) {
    final info = app.prediction.modelInfo();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.cloud_off, color: AppColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      'Offline mode — screening runs on-device. Connect a server '
                      'for patient records, reports and history.',
                      style: t.textTheme.bodyMedium),
                ),
              ]),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => ServerSettingsScreen.open(context),
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: const Text('Server settings'),
                  ),
                  if (app.online)
                    TextButton.icon(
                      onPressed: () => app.logout(),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Sign in now'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('On-device models', style: t.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        for (final e in info.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: SoftCard(
              child: Row(children: [
                Icon(e.key == 'heart' ? Icons.favorite_outline
                    : Icons.water_drop_outlined, color: AppColors.muted),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.key == 'heart' ? 'Heart disease' : 'Diabetes',
                          style: t.textTheme.titleMedium),
                      Text('${e.value['model']} · recall '
                          '${((e.value['recall'] as num) * 100).round()}%',
                          style: t.textTheme.bodySmall),
                    ],
                  ),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _statsGrid() {
    final s = _stats!;
    final models = (s['models'] as Map);
    final avgAcc = models.values.isEmpty
        ? 0.0
        : models.values
                .map((m) => (m['accuracy'] as num).toDouble())
                .reduce((a, b) => a + b) /
            models.length;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: AppSpacing.md,
      mainAxisSpacing: AppSpacing.md,
      childAspectRatio: 1.35,
      children: [
        StatTile(
            value: '${s['patients']}',
            label: 'Patients',
            icon: Icons.people_outline),
        StatTile(
            value: '${s['assessments']}',
            label: 'Assessments',
            icon: Icons.assignment_outlined),
        StatTile(
            value: '${s['high_risk']}',
            label: 'High-risk flags',
            icon: Icons.error_outline,
            color: AppColors.riskHigh),
        StatTile(
            value: '${(avgAcc * 100).round()}%',
            label: 'Model accuracy',
            icon: Icons.verified_outlined,
            color: AppColors.riskLow),
      ],
    );
  }

  Widget _riskChart() {
    final byLevel = (_stats!['by_level'] as Map).cast<String, dynamic>();
    final low = (byLevel['low'] ?? 0) as int;
    final mod = (byLevel['moderate'] ?? 0) as int;
    final high = (byLevel['high'] ?? 0) as int;
    final total = (low + mod + high).clamp(1, 1 << 30);
    final t = Theme.of(context);
    if (low + mod + high == 0) {
      return SoftCard(
        child: Row(children: [
          const Icon(Icons.insights_outlined, color: AppColors.muted),
          const SizedBox(width: 12),
          Expanded(
              child: Text('Run an assessment to see the risk distribution.',
                  style: t.textTheme.bodyMedium)),
        ]),
      );
    }
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Risk distribution', style: t.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.base),
          SizedBox(
            height: 140,
            child: Row(
              children: [
                SizedBox(
                  width: 140,
                  child: PieChart(PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 34,
                    sections: [
                      _slice(low, AppColors.riskLow, total),
                      _slice(mod, AppColors.riskModerate, total),
                      _slice(high, AppColors.riskHigh, total),
                    ],
                  )),
                ),
                const SizedBox(width: AppSpacing.base),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _legend('Low', low, AppColors.riskLow),
                      _legend('Moderate', mod, AppColors.riskModerate),
                      _legend('High', high, AppColors.riskHigh),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PieChartSectionData _slice(int v, Color c, int total) => PieChartSectionData(
        value: v.toDouble(),
        color: c,
        radius: 26,
        title: v == 0 ? '' : '$v',
        titleStyle: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
      );

  Widget _legend(String label, int v, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Container(width: 12, height: 12,
              decoration: BoxDecoration(
                  color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 8),
          Text('$label  ·  $v',
              style: Theme.of(context).textTheme.bodyMedium),
        ]),
      );

  Widget _recent() {
    final recent = (_stats!['recent'] as List);
    if (recent.isEmpty) {
      return SoftCard(
        child: Text('No assessments yet.',
            style: Theme.of(context).textTheme.bodyMedium),
      );
    }
    return Column(
      children: [
        for (final r in recent)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: SoftCard(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.base, vertical: AppSpacing.md),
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
                        Text(r['full_name'] ?? r['reference'] ?? 'Patient',
                            style: Theme.of(context).textTheme.titleSmall),
                        Text(
                            '${r['condition'] == 'heart' ? 'Heart disease' : 'Diabetes'} · '
                            '${_fmtDate(r['created_at'])}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  RiskBadge(level: r['risk_level']),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _fmtDate(String iso) {
    try {
      return DateFormat('d MMM, HH:mm').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }
}

class _NewAssessmentCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final offline = context.read<AppState>().offlineMode;
    return Material(
      borderRadius: BorderRadius.circular(AppRadius.md),
      color: AppColors.primary,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => offline
                ? ConditionPicker(
                    patient: Patient(
                        id: '', reference: '', fullName: 'Quick screening'))
                : const PatientsScreen(startAssessment: true))),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              const Icon(Icons.add_circle_outline, color: Colors.white, size: 32),
              const SizedBox(width: AppSpacing.base),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('New assessment',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                    Text('Screen a patient for diabetes or heart disease',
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

class _ProfileMenu extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return PopupMenuButton<String>(
      icon: CircleAvatar(
        backgroundColor: AppColors.primary.withValues(alpha: 0.12),
        child: Text(
          (app.user?.fullName ?? 'U').trim().isNotEmpty
              ? app.user!.fullName.trim()[0].toUpperCase()
              : 'U',
          style: const TextStyle(
              color: AppColors.primary, fontWeight: FontWeight.w700),
        ),
      ),
      onSelected: (v) {
        if (v == 'server') ServerSettingsScreen.open(context);
        if (v == 'logout') app.logout();
        if (v == 'light') app.setTheme(ThemeMode.light);
        if (v == 'dark') app.setTheme(ThemeMode.dark);
        if (v == 'system') app.setTheme(ThemeMode.system);
      },
      itemBuilder: (_) => [
        PopupMenuItem(
            enabled: false,
            child: Text('${app.user?.role ?? ''} · ${app.user?.username ?? ''}')),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'server',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.dns_outlined),
            title: Text('Server settings'),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'light', child: Text('Light theme')),
        const PopupMenuItem(value: 'dark', child: Text('Dark theme')),
        const PopupMenuItem(value: 'system', child: Text('System theme')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'logout', child: Text('Sign out')),
      ],
    );
  }
}
