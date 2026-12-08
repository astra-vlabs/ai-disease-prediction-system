import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/pdf_report.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import '../widgets/risk_gauge.dart';

/// Risk report: gauge, banded level, contributing factors, plain-language advice.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.result, required this.patient});
  final PredictionResult result;
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = AppColors.riskColor(result.riskLevel);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Risk report'),
        actions: [
          IconButton(
            tooltip: 'Export PDF',
            icon: const Icon(Icons.ios_share),
            onPressed: () => PdfReport.shareReport(
                result, patient.fullName, patient.reference),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Center(
              child: Column(
                children: [
                  RiskGauge(
                      probability: result.probability, level: result.riskLevel),
                  const SizedBox(height: AppSpacing.base),
                  RiskBadge(level: result.riskLevel, large: true),
                  const SizedBox(height: AppSpacing.sm),
                  Text('${result.title} · ${patient.fullName}',
                      style: t.textTheme.bodyMedium),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.lightbulb_outline, color: color, size: 20),
                    const SizedBox(width: 8),
                    Text('Recommendation', style: t.textTheme.titleMedium),
                  ]),
                  const SizedBox(height: AppSpacing.sm),
                  Text(result.recommendation,
                      style: t.textTheme.bodyLarge),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Contributing factors', style: t.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('What most raised this patient\'s risk score',
                      style: t.textTheme.bodySmall),
                  const SizedBox(height: AppSpacing.base),
                  FactorBars(factors: result.factors, level: result.riskLevel),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metaRow(context, 'Risk score',
                      '${result.riskPercent}% (threshold ${(result.threshold * 100).round()}%)'),
                  _metaRow(context, 'Model',
                      '${result.modelName} · v${result.modelVersion}'),
                  _metaRow(context, 'Flagged at-risk',
                      result.atRisk ? 'Yes' : 'No'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.base),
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
                      'Decision-support only — this flags risk earlier than routine '
                      'checks. It is not a diagnosis; the clinician decides.',
                      style: t.textTheme.bodySmall),
                ),
              ]),
            ),
            const SizedBox(height: AppSpacing.base),
            OutlinedButton.icon(
              onPressed: () => PdfReport.shareReport(
                  result, patient.fullName, patient.reference),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Export / share PDF report'),
            ),
            const SizedBox(height: AppSpacing.sm),
            ElevatedButton(
              onPressed: () => Navigator.of(context)
                  .popUntil((r) => r.isFirst),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: Theme.of(context).textTheme.bodyMedium),
            Text(v,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall),
          ],
        ),
      );
}
