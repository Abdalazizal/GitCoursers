import 'package:flutter/material.dart';
import '../../../core/administration/recovery_cycle/cycle_inventory.dart';
import '../foundation_design.dart';
import 'foundation_metric_grid.dart';

class RecoveryCycleInventoryCard extends StatelessWidget {
  const RecoveryCycleInventoryCard(
      {super.key, required this.title, required this.value});
  final String title;
  final CycleInventory value;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (value.hold)
              const ListTile(
                  leading: Icon(Icons.warning_amber),
                  title: Text('السياسة تتطلب المراجعة'),
                  subtitle: Text('لا حذف آلي أو استبدال للنسخ.')),
            FoundationMetricGrid(metrics: [
              FoundationMetric(
                  title: 'نسخ متحققة',
                  value: '${value.verified}',
                  icon: Icons.verified_outlined),
              FoundationMetric(
                  title: 'غير متحققة',
                  value: '${value.unverified}',
                  icon: Icons.warning_amber,
                  warning: value.unverified > 0),
              FoundationMetric(
                  title: 'بصمات مختلفة',
                  value: '${value.distinctFingerprints}',
                  icon: Icons.fingerprint),
              FoundationMetric(
                  title: 'مرشحة للمراجعة',
                  value: '${value.reviewCandidates}',
                  icon: Icons.inventory_2_outlined),
              FoundationMetric(
                  title: 'أيام مسماة متحققة',
                  value: '${value.verifiedDays}',
                  icon: Icons.calendar_today)
            ]),
            Text(
                'أحدث تاريخ في اسم الملف: ${value.newestNamedDay ?? "لا يوجد"} (ليس توقيتًا موثقًا).'),
          ])));
}
