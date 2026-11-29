import 'package:flutter/material.dart';
import '../../../core/administration/recovery_inventory/inventory_report.dart';
import '../foundation_design.dart';
import 'foundation_metric_grid.dart';
import 'recovery_inventory_coverage_card.dart';

class RecoveryInventorySummary extends StatelessWidget {
  const RecoveryInventorySummary({super.key, required this.report});
  final RecoveryInventoryReport report;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FoundationMetricGrid(metrics: [
          FoundationMetric(
              title: 'نسخ اجتازت الفحص بحسب التقرير',
              value: '${report.verified}',
              icon: Icons.inventory_2_outlined),
          FoundationMetric(
              title: 'غير متحقق منها',
              value: '${report.unverified}',
              icon: Icons.warning_amber,
              warning: report.unverified > 0),
          FoundationMetric(
              title: 'مرشحة للمراجعة فقط',
              value: '${report.candidates}',
              icon: Icons.fact_check_outlined)
        ]),
        Card(
            child: ListTile(
                leading: Icon(report.hold
                    ? Icons.pause_circle_outline
                    : Icons.info_outline),
                title: Text(report.hold
                    ? 'مراجعة الاحتفاظ موقوفة'
                    : 'سياسة الاحتفاظ للمعاينة'),
                subtitle: Text(
                    'المشروع: ${report.sourceProject}\n${report.keep} بصمات مختلفة على الأقل، و${report.days} يومًا. الملفات غير المرتبطة: ${report.ignored}.'))),
        if (report.budget != null)
          Card(
              child: ListTile(
                  leading: const Icon(Icons.speed),
                  title: Text(
                      'ميزانية الفحص: ${report.budget!.attempted} / ${report.budget!.maxAttempts} محاولة'),
                  subtitle: Text(
                      'الحد المحسوب للبيانات: ${(report.budget!.chargedBytes / 1048576).toStringAsFixed(1)} MiB • مؤجلة: ${report.budget!.skipped}. أي تأجيل يوقف ترشيحات الاحتفاظ.'))),
        if (report.coverage != null)
          RecoveryInventoryCoverageCard(coverage: report.coverage!),
      ]);
}
