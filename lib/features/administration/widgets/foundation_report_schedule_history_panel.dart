import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_schedule.dart';
import '../../../core/academy/academy_report_schedule_history.dart';

class FoundationReportScheduleHistoryPanel extends StatelessWidget {
  final List<AcademyReportScheduleRun> items;
  final bool loaded, busy, hasMore;
  final VoidCallback onLoad, onMore;
  const FoundationReportScheduleHistoryPanel(
      {super.key,
      required this.items,
      required this.loaded,
      required this.busy,
      required this.hasMore,
      required this.onLoad,
      required this.onMore});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('سجل التشغيل', style: Theme.of(context).textTheme.titleLarge),
            OutlinedButton(
                onPressed: busy ? null : onLoad,
                child: const Text('تحميل السجل')),
            if (loaded && items.isEmpty)
              const HorizonInlineEmpty('لا توجد نتائج تشغيل مسجلة.'),
            for (final r in items)
              ListTile(
                  leading: Icon(r.status == 'failed'
                      ? Icons.error_outline
                      : Icons.receipt_long_outlined),
                  title: Text(AcademyReportSchedule.statusLabel(r.status)),
                  subtitle: Text(
                      '${AcademyReportSchedule.timeLabel(r.atMs)} • مراجعة ${r.revision}\n${r.snapshotId ?? 'لا لقطة محفوظة'}')),
            if (hasMore)
              OutlinedButton(
                  onPressed: busy ? null : onMore, child: const Text('المزيد'))
          ])));
}
