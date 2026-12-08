import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'condition_picker.dart';

/// A single patient's record: past assessments and a risk-over-time trend chart.
class PatientHistoryScreen extends StatefulWidget {
  const PatientHistoryScreen({super.key, required this.patient});
  final Patient patient;

  @override
  State<PatientHistoryScreen> createState() => _PatientHistoryScreenState();
}

class _PatientHistoryScreenState extends State<PatientHistoryScreen> {
  List<HistoryEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data =
          await context.read<AppState>().api.patientHistory(widget.patient.id);
      final hist = (data['history'] as List)
          .map((e) => HistoryEntry.fromJson(e))
          .toList();
      if (mounted) setState(() => _entries = hist);
    } catch (_) {
      // keep empty
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.patient.fullName)),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ConditionPicker(patient: widget.patient)));
          _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('New assessment'),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.base),
                  children: [
                    Text('${widget.patient.reference}'
                        '${widget.patient.sex != null ? ' · ${widget.patient.sex}' : ''}',
                        style: t.textTheme.bodyMedium),
                    const SizedBox(height: AppSpacing.base),
                    for (final cond in ['diabetes', 'heart'])
                      _trendCard(cond),
                    const SizedBox(height: AppSpacing.base),
                    Text('Assessments', style: t.textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.sm),
                    if (_entries.isEmpty)
                      SoftCard(
                          child: Text('No assessments recorded yet.',
                              style: t.textTheme.bodyMedium))
                    else
                      for (final e in _entries.reversed) _entryTile(e),
                    const SizedBox(height: 80),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _trendCard(String condition) {
    final points = _entries.where((e) => e.condition == condition).toList();
    if (points.length < 2) return const SizedBox.shrink();
    final title = condition == 'heart' ? 'Heart disease' : 'Diabetes';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.base),
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$title — risk trend',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.base),
            SizedBox(
              height: 160,
              child: LineChart(LineChartData(
                minY: 0,
                maxY: 100,
                gridData: FlGridData(
                    show: true,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (v) => FlLine(
                        color: Theme.of(context).dividerColor, strokeWidth: 1),
                    drawVerticalLine: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 32,
                          interval: 25,
                          getTitlesWidget: (v, _) => Text('${v.toInt()}',
                              style:
                                  Theme.of(context).textTheme.bodySmall))),
                  bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    isCurved: true,
                    color: AppColors.primary,
                    barWidth: 3,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.primary.withValues(alpha: 0.12)),
                    spots: [
                      for (var i = 0; i < points.length; i++)
                        FlSpot(i.toDouble(), points[i].probability * 100),
                    ],
                  ),
                ],
              )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entryTile(HistoryEntry e) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SoftCard(
        child: Row(
          children: [
            Icon(
                e.condition == 'heart'
                    ? Icons.favorite_outline
                    : Icons.water_drop_outlined,
                color: AppColors.muted),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.condition == 'heart' ? 'Heart disease' : 'Diabetes',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text(
                      '${(e.probability * 100).round()}% · ${_fmt(e.createdAt)}',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            RiskBadge(level: e.riskLevel),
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
