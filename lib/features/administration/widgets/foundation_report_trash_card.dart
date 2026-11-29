import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_trash.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportTrashCard extends StatelessWidget {
  final AcademyReportTrashEntry entry;
  final bool busy;
  final String? uid;
  final VoidCallback onOpen,
      onRestore,
      onRequest,
      onApprove,
      onReject,
      onCancel;
  const FoundationReportTrashCard(
      {super.key,
      required this.entry,
      required this.busy,
      required this.uid,
      required this.onOpen,
      required this.onRestore,
      required this.onRequest,
      required this.onApprove,
      required this.onReject,
      required this.onCancel});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SelectableText(entry.id),
            Text(
                'نُقلت UTC: ${AcademyReportSchedule.timeLabel(entry.removedAtMs)}'),
            Text(entry.reason),
            Text(
                'متاح لطلب الحذف النهائي بعد: ${AcademyReportSchedule.timeLabel(entry.purgeEligibleAtMs)}'),
            if (entry.purgePending) ...[
              Text(
                  'طلب حذف معلق حتى ${AcademyReportSchedule.timeLabel(entry.expiresAtMs)}'),
              SelectableText('مقدم الطلب: ${entry.requestedBy}')
            ],
            Wrap(spacing: 8, runSpacing: 4, children: [
              OutlinedButton(
                  onPressed: busy ? null : onOpen, child: const Text('معاينة')),
              FilledButton(
                  onPressed: busy ? null : onRestore,
                  child: const Text('استعادة')),
              if (!entry.purgePending)
                OutlinedButton(
                    onPressed: busy ? null : onRequest,
                    child: const Text('طلب حذف نهائي')),
              if (entry.requestedBy == uid)
                OutlinedButton(
                    onPressed: busy ? null : onCancel,
                    child: const Text('سحب طلب الحذف')),
              if (entry.purgePending && entry.requestedBy != uid) ...[
                OutlinedButton(
                    onPressed: busy ? null : onApprove,
                    child: const Text('اعتماد الحذف النهائي')),
                OutlinedButton(
                    onPressed: busy ? null : onReject,
                    child: const Text('رفض الطلب'))
              ]
            ])
          ])));
}
