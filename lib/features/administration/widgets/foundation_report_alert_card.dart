import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_alert.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportAlertCard extends StatelessWidget {
  final AcademyReportAlert alert;
  final bool busy;
  final VoidCallback onAck;
  const FoundationReportAlertCard(
      {super.key,
      required this.alert,
      required this.busy,
      required this.onAck});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ListTile(
                leading: Icon(alert.acknowledged
                    ? Icons.check_circle_outline
                    : Icons.warning_amber),
                title:
                    Text(AcademyReportSchedule.statusLabel(alert.run.status)),
                subtitle:
                    Text(AcademyReportSchedule.timeLabel(alert.run.atMs))),
            if (alert.run.snapshotId != null)
              SelectableText('اللقطة: ${alert.run.snapshotId}'),
            if (alert.acknowledged)
              Text('تمت المراجعة: ${alert.reason}')
            else
              OutlinedButton(
                  onPressed: busy ? null : onAck,
                  child: const Text('تسجيل الاطلاع مع السبب'))
          ])));
}
