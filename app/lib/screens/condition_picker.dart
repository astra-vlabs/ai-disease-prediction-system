import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';
import 'new_assessment_screen.dart';

/// Choose which condition to screen for, before entering the assessment form.
class ConditionPicker extends StatelessWidget {
  const ConditionPicker({super.key, required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final conditions = context.watch<AppState>().conditions.values.toList();
    return Scaffold(
      appBar: AppBar(title: Text(patient.fullName)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Text('What are you screening for?',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.lg),
            for (final c in conditions)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: SoftCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          NewAssessmentScreen(patient: patient, condition: c))),
                  child: Row(
                    children: [
                      Container(
                        height: 52,
                        width: 52,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Icon(
                            c.key == 'heart'
                                ? Icons.favorite
                                : Icons.water_drop,
                            color: AppColors.primary),
                      ),
                      const SizedBox(width: AppSpacing.base),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.title,
                                style: Theme.of(context).textTheme.titleLarge),
                            Text('${c.fields.length} clinical inputs',
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward, color: AppColors.muted),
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
