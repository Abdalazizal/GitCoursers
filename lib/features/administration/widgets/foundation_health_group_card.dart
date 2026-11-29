import 'package:flutter/material.dart';
import '../../../core/academy/academy_operations_health.dart';

class FoundationHealthGroupCard extends StatelessWidget {
  const FoundationHealthGroupCard(
      {super.key, required this.name, required this.group});
  final String name;
  final OperationsHealthGroup group;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(name,
                      style: Theme.of(context).textTheme.titleMedium)),
              Icon(group.status == 'available'
                  ? Icons.analytics_outlined
                  : Icons.info_outline)
            ]),
            const SizedBox(height: 8),
            Text(group.total == null ? 'العدادات غير متاحة' : '${group.total}',
                style: Theme.of(context).textTheme.headlineSmall),
            Text(group.attention == null
                ? 'لا يمكن حساب حالات المراجعة'
                : 'حالات للمراجعة: ${group.attention}'),
            if (group.status == 'inconsistent')
              Text(
                  'عدادات غير متطابقة أو غير مصنفة: ${group.unclassified ?? "—"}'),
            for (final e in group.states.entries)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    Expanded(
                        child: Text(
                            AcademyOperationsHealth.states[e.key] ?? e.key)),
                    Text('${e.value}')
                  ]))
          ])));
}
