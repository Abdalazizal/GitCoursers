import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';
import '../../../core/administration/recovery_bundle/bundle_stage_report.dart';
import '../../../core/administration/recovery_bundle/bundle_migration_report.dart';
import '../../../app/institution_visual_theme.dart';

class BundleStageReportCard extends StatelessWidget {
  const BundleStageReportCard(
      {super.key, required this.report, required this.plan});
  final BundleStageReport report;
  final BundleMigrationReport? plan;
  @override
  Widget build(BuildContext context) {
    final p = plan,
        r = report,
        scheme = Theme.of(context).colorScheme,
        matched = p != null && r.matches(p);
    final visual = Theme.of(context).extension<InstitutionVisualTheme>();
    return Card(
        child: Padding(
            padding: EdgeInsets.all(visual?.mode == 'snow'
                ? visual!.options.verticalPadding
                : 12.0),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                          matched
                              ? Icons.fact_check_outlined
                              : Icons.info_outline,
                          color: matched
                              ? scheme.primary
                              : scheme.onSurfaceVariant),
                      title: Text(p == null
                          ? 'تقرير إنشاء الحزمة المحلية'
                          : matched
                              ? 'التقرير يطابق خطة المعاينة المستوردة'
                              : 'تعارض بين الخطة وتقرير الإنشاء'),
                      subtitle: const Text(
                          'لا يثبت التقرير وحده سلامة التخزين الآن أو صلاحية الترحيل الإنتاجي.')),
                  HorizonFlow(spacing: 8, runSpacing: 6, children: [
                    HorizonInfoChip(label: Text('${r.records} سجلًا')),
                    HorizonInfoChip(label: Text('${r.assets} مرفقًا')),
                    HorizonInfoChip(
                        label: Text(
                            '${(r.bytes / 1048576).toStringAsFixed(2)} MiB'))
                  ]),
                  ExpansionTile(title: const Text('أدلة الحزمة'), children: [
                    for (final pair in [
                      ('خطة الترحيل', r.migrationDigest),
                      ('اعتماد الإنشاء', r.approval),
                      ('المصدر', r.sourceDigest),
                      ('الوجهة', r.targetDigest),
                      ('بصمة اتحاد السجلات', r.mergedFingerprint),
                      ('بصمة الحزمة المشفرة', r.bundleDigest),
                      ('بصمة التقرير', r.digest)
                    ])
                      ListTile(
                          title: Text(pair.$1),
                          subtitle: SelectableText(pair.$2,
                              textDirection: TextDirection.ltr))
                  ]),
                ])));
  }
}
