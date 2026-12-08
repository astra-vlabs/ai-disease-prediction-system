import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/design_tokens.dart';

/// A soft, hairline-bordered card matching DESIGN.md's single elevation tier.
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: Theme.of(context).dividerColor),
            boxShadow: dark ? null : kCardShadow,
          ),
          padding: padding ?? const EdgeInsets.all(AppSpacing.base),
          child: child,
        ),
      ),
    );
  }
}

/// Pill badge showing a risk level in its clinical colour.
class RiskBadge extends StatelessWidget {
  const RiskBadge({super.key, required this.level, this.large = false});
  final String level;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.riskColor(level);
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: large ? 16 : 10, vertical: large ? 8 : 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_icon(level), size: large ? 18 : 14, color: color),
        const SizedBox(width: 6),
        Text('${level[0].toUpperCase()}${level.substring(1)} risk',
            style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: large ? 15 : 12)),
      ]),
    );
  }

  IconData _icon(String level) => switch (level) {
        'high' => Icons.error_outline,
        'moderate' => Icons.warning_amber_rounded,
        _ => Icons.check_circle_outline,
      };
}

/// Compact stat tile for dashboards.
class StatTile extends StatelessWidget {
  const StatTile(
      {super.key,
      required this.value,
      required this.label,
      required this.icon,
      this.color});
  final String value, label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SoftCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Icon(icon, color: c, size: 18),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    maxLines: 1,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

/// Horizontal bars showing each contributing factor's relative impact.
class FactorBars extends StatelessWidget {
  const FactorBars({super.key, required this.factors, required this.level});
  final List<ContributingFactor> factors;
  final String level;

  @override
  Widget build(BuildContext context) {
    if (factors.isEmpty) {
      return Text('No individual factor strongly raised the risk.',
          style: Theme.of(context).textTheme.bodyMedium);
    }
    final maxImpact =
        factors.map((f) => f.impact).reduce((a, b) => a > b ? a : b);
    final color = AppColors.riskColor(level);
    return Column(
      children: [
        for (final f in factors)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${f.label}: ${f.value}',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall),
                    Text('+${(f.impact * 100).toStringAsFixed(0)}%',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: color, fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOut,
                    tween: Tween(
                        begin: 0,
                        end: maxImpact == 0 ? 0 : f.impact / maxImpact),
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 8,
                      backgroundColor: Theme.of(context).dividerColor,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Thin banner shown when the app is offline.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.onRetry, this.onSettings});
  final VoidCallback? onRetry;
  final VoidCallback? onSettings;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.error.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(children: [
        const Icon(Icons.cloud_off, size: 16, color: AppColors.error),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Offline — screening still works on-device.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.error)),
        ),
        if (onSettings != null)
          IconButton(
            tooltip: 'Server settings',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.dns_outlined,
                size: 18, color: AppColors.error),
            onPressed: onSettings,
          ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: const Text('Retry')),
      ]),
    );
  }
}
