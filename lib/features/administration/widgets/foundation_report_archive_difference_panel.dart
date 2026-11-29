import 'package:flutter/material.dart';
import '../../../core/academy/academy_enterprise_report.dart';
import '../../../core/academy/academy_report_archive_difference.dart';

class FoundationReportArchiveDifferencePanel extends StatelessWidget {
  const FoundationReportArchiveDifferencePanel(
      {super.key, required this.difference});
  final AcademyReportArchiveDifference difference;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
            'الفروق بين عدادات محفوظة في وقتين؛ ليست معدلات نمو أو دليلًا على تغير الأداء.'),
        for (final e in difference.groups.entries)
          Card(
              child: ExpansionTile(
                  title: Text(AcademyEnterpriseReport.groupLabels[e.key]!),
                  children: e.value == null
                      ? [
                          const ListTile(
                              title: Text(
                                  'المقارنة غير متاحة لقسم جزئي أو متعارض.'))
                        ]
                      : [
                          for (final m in e.value!.entries)
                            ListTile(
                                title: Text(AcademyEnterpriseReport
                                    .metricLabels[e.key]![m.key]!),
                                trailing: Text(
                                    m.value > 0 ? '+${m.value}' : '${m.value}'))
                        ]))
      ]);
}
