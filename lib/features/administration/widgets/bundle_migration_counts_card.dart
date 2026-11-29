import 'package:flutter/material.dart';
import '../../../core/administration/recovery_bundle/bundle_migration_counts.dart';
import 'foundation_metric_grid.dart';
import '../foundation_design.dart';

class BundleMigrationCountsCard extends StatelessWidget {
  const BundleMigrationCountsCard(
      {super.key, required this.title, required this.counts});
  final String title;
  final BundleMigrationCounts counts;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            FoundationMetricGrid(metrics: [
              FoundationMetric(
                  title: 'إضافات محتملة',
                  value: '${counts.add}',
                  icon: Icons.add_circle_outline),
              FoundationMetric(
                  title: 'مطابقة',
                  value: '${counts.match}',
                  icon: Icons.check_circle_outline),
              FoundationMetric(
                  title: 'تعارضات',
                  value: '${counts.conflict}',
                  icon: Icons.warning_amber,
                  warning: counts.conflict > 0),
              FoundationMetric(
                  title: 'محفوظة في الوجهة',
                  value: '${counts.retain}',
                  icon: Icons.lock_outline)
            ])
          ])));
}
