import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/pdf_report.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';

/// Practitioner reports inbox — assessments from patients they registered,
/// including self-reported ones (report routing).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Map<String, dynamic>> _reports = [];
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
    try {
      final r = await context.read<AppState>().api.reportsInbox();
      if (mounted) setState(() => _reports = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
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
            Text('Reports', style: t.textTheme.headlineMedium),
            Text('Assessments from your patients', style: t.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.base),
            if (_loading)
              const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              SoftCard(
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: AppColors.muted),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Reports need a connection.',
                      style: t.textTheme.bodyMedium)),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ]),
              )
            else if (_reports.isEmpty)
              SoftCard(
                  child: Text('No reports yet.', style: t.textTheme.bodyMedium))
            else
              for (final r in _reports) _reportTile(r),
          ],
        ),
      ),
    );
  }

  Widget _reportTile(Map<String, dynamic> r) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SoftCard(
        onTap: () => _openReport(r),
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
                  Row(
                    children: [
                      Flexible(
                        child: Text(r['full_name'] ?? 'Patient',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.titleMedium),
                      ),
                      if (r['self_reported'] == true) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                          child: Text('self-reported',
                              style: t.textTheme.bodySmall
                                  ?.copyWith(color: AppColors.primary)),
                        ),
                      ],
                    ],
                  ),
                  Text(
                      '${r['condition'] == 'heart' ? 'Heart disease' : 'Diabetes'} · '
                      '${_fmt(r['created_at'])}',
                      style: t.textTheme.bodySmall),
                ],
              ),
            ),
            RiskBadge(level: r['risk_level']),
          ],
        ),
      ),
    );
  }

  void _openReport(Map<String, dynamic> r) {
    final result = PredictionResult.fromJson(
        (r['result'] as Map).cast<String, dynamic>());
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (_) => _ReportSheet(report: result, name: r['full_name']),
    );
  }

  String _fmt(String iso) {
    try {
      return DateFormat('d MMM, HH:mm').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }
}

class _ReportSheet extends StatelessWidget {
  const _ReportSheet({required this.report, required this.name});
  final PredictionResult report;
  final String? name;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text('${report.title} — ${name ?? 'Patient'}',
                      style: t.textTheme.titleLarge)),
              RiskBadge(level: report.riskLevel),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          Text('Risk score: ${report.riskPercent}%',
              style: t.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.sm),
          Text(report.recommendation, style: t.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.base),
          if (report.factors.isNotEmpty) ...[
            Text('Contributing factors', style: t.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            FactorBars(factors: report.factors, level: report.riskLevel),
          ],
          const SizedBox(height: AppSpacing.base),
          OutlinedButton.icon(
            onPressed: () =>
                PdfReport.shareReport(report, name, null),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Export PDF'),
          ),
        ],
      ),
    );
  }
}
