import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_retention.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportRetentionPanel extends StatelessWidget {
  final AcademyReportRetentionPlan? plan;
  final bool busy, enabled;
  final VoidCallback onPreview, onApply;
  const FoundationReportRetentionPanel(
      {super.key,
      required this.plan,
      required this.busy,
      required this.enabled,
      required this.onPreview,
      required this.onApply});
  @override
  Widget build(BuildContext context) {
    final p = plan;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('الاحتفاظ بالأرشيف',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text(
                      'المعاينة لا تحذف شيئًا. عند التأكيد تُنقل لقطات التقرير المحددة إلى سلة الاستعادة، وليس السجلات الأصلية. يحتفظ النظام بأحدث لقطة للفترة.'),
                  OutlinedButton(
                      onPressed: busy || !enabled ? null : onPreview,
                      child: const Text('معاينة اللقطات المؤهلة للنقل')),
                  if (p != null) ...[
                    Text(
                        'العدد: ${p.items.length} • قبل: ${AcademyReportSchedule.timeLabel(p.cutoffMs)}'),
                    if (p.protectedId != null)
                      SelectableText('اللقطة المحمية: ${p.protectedId}'),
                    if (p.more)
                      const Text(
                          'توجد دفعات إضافية؛ أعد المعاينة بعد التنفيذ.'),
                    for (final r in p.items)
                      ListTile(
                          title: SelectableText(r.id),
                          subtitle: Text(
                              AcademyReportSchedule.timeLabel(r.createdAtMs))),
                    SelectableText('بصمة المعاينة: ${p.digest}'),
                    FilledButton(
                        onPressed: busy || p.items.isEmpty ? null : onApply,
                        child: const Text('تأكيد نقل هذه الدفعة إلى السلة'))
                  ]
                ])));
  }
}
