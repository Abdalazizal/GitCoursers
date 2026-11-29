import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportScheduleStatusPanel extends StatelessWidget {
  final AcademyReportSchedule policy;
  const FoundationReportScheduleStatusPanel({super.key, required this.policy});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('حالة التشغيل المحفوظة',
                style: Theme.of(context).textTheme.titleLarge),
            Text(policy.enabled ? 'الجدولة مفعّلة' : 'الجدولة متوقفة'),
            Text(AcademyReportSchedule.statusLabel(policy.lastStatus)),
            Text(policy.minuteOfDayUtc == null
                ? 'توقيت نسبي من آخر حفظ'
                : 'دقيقة UTC المقررة: ${policy.minuteOfDayUtc}'),
            Text(
                'الوقت المستحق أو نهاية الحجز UTC: ${AcademyReportSchedule.timeLabel(policy.nextRunMs)}'),
            Text(
                'آخر نتيجة UTC: ${AcademyReportSchedule.timeLabel(policy.lastRunMs)}'),
            Text('الإخفاقات المتتالية: ${policy.failures}'),
            if (policy.lastSnapshotId != null)
              SelectableText('آخر لقطة: ${policy.lastSnapshotId}'),
            if (policy.configuredBy != null)
              SelectableText('المسؤول: ${policy.configuredBy}'),
            if (policy.reason != null) Text('سبب الإعداد: ${policy.reason}'),
            const Text(
                'الوقت المستحق ليس ضمانًا للتنفيذ؛ قد تتأخر المهمة عند الازدحام أو تعذر الصلاحيات.')
          ])));
}
