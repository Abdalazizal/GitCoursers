import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_policy_revision.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportPolicyRevisionCard extends StatelessWidget {
  final AcademyReportPolicyRevision item;
  final bool busy;
  final VoidCallback onRestore;
  const FoundationReportPolicyRevisionCard(
      {super.key,
      required this.item,
      required this.busy,
      required this.onRestore});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('المراجعة ${item.revision}',
                style: Theme.of(context).textTheme.titleMedium),
            Text(AcademyReportSchedule.timeLabel(item.atMs)),
            Text(item.enabled ? 'جدولة مفعلة' : 'جدولة متوقفة'),
            Text(
                'الفاصل ${item.intervalDays} يوم • الاحتفاظ ${item.retentionDays == 0 ? 'دائم' : '${item.retentionDays} يوم'}'),
            Text(item.minuteOfDayUtc == null
                ? 'توقيت نسبي'
                : 'دقيقة UTC: ${item.minuteOfDayUtc}'),
            if (item.sourceRevision != null)
              Text('استعادة من المراجعة ${item.sourceRevision}'),
            Text('المنفذ: ${item.actor}'),
            Text(item.reason),
            SelectableText(item.digest),
            OutlinedButton(
                onPressed: busy ? null : onRestore,
                child: const Text('استعادة هذه الإعدادات كمراجعة جديدة'))
          ])));
}
