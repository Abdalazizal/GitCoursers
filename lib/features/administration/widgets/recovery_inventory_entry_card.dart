import 'package:flutter/material.dart';
import '../../../core/administration/recovery_inventory/inventory_entry.dart';

class RecoveryInventoryEntryCard extends StatelessWidget {
  const RecoveryInventoryEntryCard({super.key, required this.entry});
  final RecoveryInventoryEntry entry;
  static const labels = {
    'recent': 'نسخة حديثة — احتفاظ',
    'minimum_distinct_snapshots': 'احتفاظ بالحد الأدنى',
    'review_candidate': 'مرشحة للمراجعة فقط',
    'inventory_hold': 'موقوفة بسبب حالة الجرد',
    'hold_unverified': 'غير متحقق منها — لا تحذف'
  };
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(
                  entry.verified
                      ? Icons.verified_outlined
                      : Icons.warning_amber_outlined,
                  color: entry.verified
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error),
              const SizedBox(width: 8),
              Expanded(child: Text(labels[entry.decision] ?? entry.decision))
            ]),
            if (entry.status == 'budget_exceeded')
              const Text(
                  'لم تُفحص هذه النسخة ضمن ميزانية الفحص؛ لا تعتبر تالفة أو آمنة.'),
            if (entry.day != null)
              Text('${entry.day} • ${entry.records} سجلًا'),
            SelectableText(entry.name,
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.bodySmall),
          ])));
}
