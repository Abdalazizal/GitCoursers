import 'package:flutter/material.dart';
import 'learning_inbox_model.dart';

class LearningInboxSummary extends StatelessWidget {
  const LearningInboxSummary({super.key, required this.counts});
  final LearningInboxCounts? counts;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مركز إشعاراتك الخاصة',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
                'تنبيهات الإنجاز والتدريب والتقويم المحفوظة داخل التطبيق. لا تمثل درجات رسمية أو إثباتًا لاستمرار الموعد.'),
            const SizedBox(height: 12),
            Wrap(spacing: 18, runSpacing: 12, children: [
              for (final entry in {
                'الإجمالي': counts?.total,
                'غير المقروء': counts?.unread,
                'المقروء': counts?.read
              }.entries)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${entry.value ?? "—"}',
                      style: Theme.of(context).textTheme.headlineSmall),
                  Text(entry.key)
                ])
            ]),
            if (counts?.consistent == false)
              const Text('تغيرت العدادات أثناء القراءة؛ حدّث النتائج.'),
          ])));
}
