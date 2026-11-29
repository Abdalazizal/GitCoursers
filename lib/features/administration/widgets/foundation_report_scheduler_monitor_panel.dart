import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_schedule.dart';
import '../../../core/academy/academy_report_scheduler_monitor.dart';

class FoundationReportSchedulerMonitorPanel extends StatelessWidget {
  final AcademyReportSchedulerMonitor? monitor;
  final bool busy;
  final VoidCallback onLoad;
  const FoundationReportSchedulerMonitorPanel(
      {super.key,
      required this.monitor,
      required this.busy,
      required this.onLoad});
  @override
  Widget build(BuildContext context) {
    final m = monitor;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('مراقبة العامل على مستوى المنصة',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text(
                      'نتائج آخر دورة مسجلة لجميع المؤسسات، وليست مؤشرات المؤسسة المحددة.'),
                  OutlinedButton(
                      onPressed: busy ? null : onLoad,
                      child: const Text('تحديث حالة العامل')),
                  if (m != null) ...[
                    Text(
                        'آخر دورة UTC: ${AcademyReportSchedule.timeLabel(m.lastTickMs)}'),
                    for (final k in AcademyReportSchedulerMonitor.keys)
                      ListTile(
                          dense: true,
                          title: Text(AcademyReportSchedulerMonitor.labels[k]!),
                          trailing: Text('${m.stats[k]}'))
                  ]
                ])));
  }
}
