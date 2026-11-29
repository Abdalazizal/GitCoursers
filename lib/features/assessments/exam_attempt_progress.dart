import 'package:flutter/material.dart';

/// Counts completion, never correctness. Local answers may differ from the
/// last server-confirmed snapshot; neither count is an official score.
class ExamAttemptProgress extends StatelessWidget {
  const ExamAttemptProgress(
      {super.key,
      required this.total,
      required this.answered,
      required this.saved,
      required this.hasUnsavedChanges});

  final int total, answered, saved;
  final bool hasUnsavedChanges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تقدّم الإجابات', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('المجاب عنها: $answered من $total'),
                if (total > 0)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(
                          value: answered / total,
                          semanticsLabel: 'نسبة إكمال الإجابات')),
                Text('المتبقي: ${total - answered}'),
                Text('المحفوظ على الخادم: $saved من $total'),
                if (hasUnsavedChanges)
                  Text('توجد تعديلات غير محفوظة',
                      style: TextStyle(color: theme.colorScheme.error)),
                const Text(
                    'هذا المؤشر لإكمال الإجابات فقط، وليس درجة الاختبار.'),
              ],
            )));
  }
}
