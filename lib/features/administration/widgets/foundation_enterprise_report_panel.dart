import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../core/academy/academy_enterprise_report.dart';

/// Reusable responsive metrics panel, in the snow-style scoped report surface.
class FoundationEnterpriseReportPanel extends StatelessWidget {
  const FoundationEnterpriseReportPanel(
      {super.key, required this.report, required this.group});
  final AcademyEnterpriseReport report;
  final String group;
  @override
  Widget build(BuildContext context) {
    final metrics = AcademyEnterpriseReport.metricLabels[group]!,
        values = report.groups[group];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(AcademyEnterpriseReport.groupLabels[group]!,
                      style: Theme.of(context).textTheme.titleLarge),
                  if (values == null)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                            'تعذر استعلام هذا القسم. لا تُعامل النتيجة المفقودة كصفر.'))
                  else ...[
                    if (report.inconsistent.contains(group))
                      const Text(
                          'تغيرت البيانات أو ظهرت عدادات متعارضة؛ أعد التحميل.'),
                    LayoutBuilder(builder: (context, box) {
                      final width = box.maxWidth > 560
                          ? (box.maxWidth - 12) / 2
                          : box.maxWidth;
                      return Wrap(spacing: 12, runSpacing: 12, children: [
                        for (final e in metrics.entries)
                          SizedBox(
                              width: width,
                              child: DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerLow,
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 12),
                                      border: Border.all(
                                          color:
                                              Theme.of(context).dividerColor)),
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                values[e.key]?.toString() ??
                                                    'غير محدد',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineSmall),
                                            Text(e.value)
                                          ]))))
                      ]);
                    })
                  ]
                ])));
  }
}
