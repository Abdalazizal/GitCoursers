import 'package:flutter/material.dart';
import '../../../core/administration/recovery_cycle/cycle_report.dart';

class RecoveryCycleStatusTile extends StatelessWidget {
  const RecoveryCycleStatusTile(
      {super.key,
      required this.report,
      required this.onOpen,
      required this.selected});
  final RecoveryCycleReport report;
  final VoidCallback onOpen;
  final bool selected;
  static String label(String status) => switch (status) {
        'verified' => 'متحققة بحسب التقرير',
        'review_required' => 'تحتاج مراجعة',
        _ => 'غير مكتملة'
      };
  @override
  Widget build(BuildContext context) => Card(
      child: ListTile(
          selected: selected,
          onTap: onOpen,
          leading: Icon(
              report.status == 'verified'
                  ? Icons.verified_outlined
                  : Icons.warning_amber,
              color: report.status == 'verified'
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error),
          title: Text(label(report.status)),
          subtitle: Text('${report.started.toLocal()}\n${report.runId}'),
          trailing: const Icon(Icons.chevron_left)));
}
