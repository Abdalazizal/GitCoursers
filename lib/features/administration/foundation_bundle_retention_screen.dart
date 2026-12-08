import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/administration/recovery_bundle/bundle_retention_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/bounded_report_picker.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationBundleRetentionScreen extends StatelessWidget {
  const FoundationBundleRetentionScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'سياسة الاحتفاظ بالحزم الموحدة',
      builder: (_) => _FoundationBundleRetentionScreenBody());
}

class _FoundationBundleRetentionScreenBody extends StatefulWidget {
  const _FoundationBundleRetentionScreenBody();

  @override
  State<_FoundationBundleRetentionScreenBody> createState() =>
      _RetentionState();
}

class _RetentionState extends FoundationInstitutionAdminState<
    _FoundationBundleRetentionScreenBody> {
  final project = TextEditingController();
  BundleRetentionReport? report;
  String decision = 'all', query = '';
  int generation = 0;
  @override
  void clearData() {
    report = null;
    decision = 'all';
    query = '';
    generation++;
  }

  @override
  void dispose() {
    project.dispose();
    super.dispose();
  }

  Future<void> open() => run(() async {
        final inst = institution.text.trim(), source = project.text.trim();
        bool active() =>
            mounted &&
            same &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        setState(clearData);
        final picked = await pickBoundedReports(
            maxBytes: BundleRetentionReport.maxBytes, active: active);
        if (picked == null || !active()) return;
        final parsed = BundleRetentionReport.parse(picked.single, inst, source);
        if (active()) setState(() => report = parsed);
      });
  Future<void> export(List<BundleRetentionRow> rows) => run(() async {
        if (!same || rows.isEmpty) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'تصدير معاينة الاحتفاظ',
            fileName: 'shca_retention_review.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes: Uint8List.fromList(
                utf8.encode(BundleRetentionReport.csv(rows))));
      });
  @override
  Widget build(BuildContext context) {
    final r = report,
        rows = r?.filter(decision, query) ?? <BundleRetentionRow>[];
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('سياسة الاحتفاظ بالحزم الموحدة')),
            body: !same
                ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
                : Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const Card(
                                  child: ListTile(
                                      leading: Icon(Icons.shield_outlined),
                                      title: Text('لا حذف تلقائي'),
                                      subtitle: Text(
                                          'تواريخ الدورة غير مصدقة. المرشحون للمراجعة اليدوية فقط، وليسوا أوامر حذف. التقرير محلي غير موقع؛ أعد تدقيق الملفات قبل أي إجراء.'))),
                              institutionField(),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: project,
                                  enabled: !busy,
                                  decoration: const InputDecoration(
                                      labelText: 'مشروع المصدر'),
                                  onChanged: (_) => setState(clearData)),
                              FilledButton.icon(
                                  onPressed: busy ? null : open,
                                  icon: const Icon(Icons.folder_open),
                                  label: const Text('فتح تقرير السياسة')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (r != null) ...[
                                Card(
                                    child: ListTile(
                                        leading: Icon(r.hold
                                            ? Icons.warning_amber
                                            : Icons.rule),
                                        title: Text(r.hold
                                            ? 'السياسة متوقفة بحسب التقرير'
                                            : 'نتائج مراجعة الاحتفاظ'),
                                        subtitle: Text(
                                            'الحد: ${r.minDistinct} بصمات • ${r.minRuns} دورات • ${r.minDays} يومًا\nوقت التقرير: ${r.checked.toIso8601String()}'))),
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'الدورات في الجرد',
                                      value: '${r.catalog}',
                                      icon: Icons.inventory_2_outlined),
                                  FoundationMetric(
                                      title: 'مطابقة الأدلة',
                                      value: '${r.matched}',
                                      icon: Icons.verified_outlined),
                                  FoundationMetric(
                                      title: 'بصمات مستقلة',
                                      value: '${r.distinct}',
                                      icon: Icons.fingerprint),
                                  FoundationMetric(
                                      title: 'مرشحة للمراجعة',
                                      value: '${r.candidates}',
                                      icon: Icons.fact_check_outlined),
                                  FoundationMetric(
                                      title: 'فجوات الأدلة',
                                      value: '${r.unmatched}',
                                      icon: Icons.warning_amber,
                                      warning: r.unmatched > 0),
                                  FoundationMetric(
                                      title: 'تقارير غير صالحة',
                                      value: '${r.invalidReports}',
                                      icon: Icons.warning_amber,
                                      warning: r.invalidReports > 0)
                                ]),
                                for (final why in r.reasons)
                                  ListTile(
                                      leading: const Icon(Icons.warning_amber),
                                      title: Text(BundleRetentionReport
                                          .reasonLabels[why]!)),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    key: ValueKey(generation),
                                    decoration: const InputDecoration(
                                        labelText: 'بحث بالمعرف أو البصمة'),
                                    onChanged: (v) =>
                                        setState(() => query = v)),
                                Wrap(spacing: 8, children: [
                                  for (final e in {
                                    'all': 'الكل',
                                    ...BundleRetentionRow.labels
                                  }.entries)
                                    ChoiceChip(
                                        label: Text(e.value),
                                        selected: decision == e.key,
                                        onSelected: (_) =>
                                            setState(() => decision = e.key))
                                ]),
                                if (rows.isEmpty)
                                  const HorizonInlineEmpty(
                                      'لا توجد نتائج مطابقة'),
                                for (final row in rows)
                                  Card(
                                      child: ExpansionTile(
                                          title: Text(BundleRetentionRow
                                              .labels[row.decision]!),
                                          subtitle: Text(
                                              '${row.finished.toLocal()} • ${(row.bytes / 1048576).toStringAsFixed(2)} MiB'),
                                          children: [
                                        ListTile(
                                            title: const Text('معرف الدورة'),
                                            subtitle:
                                                SelectableText(row.runId)),
                                        ListTile(
                                            title: const Text(
                                                'بصمة البيانات والحزمة'),
                                            subtitle: SelectableText(
                                                '${row.fingerprint}\n${row.bundleDigest}'))
                                      ])),
                                Card(
                                    child: ListTile(
                                        title: const Text('بصمة الخطة'),
                                        subtitle: SelectableText(r.digest))),
                                OutlinedButton.icon(
                                    onPressed: busy || rows.isEmpty
                                        ? null
                                        : () => export(rows),
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text(
                                        'تصدير النتائج المصفاة CSV')),
                              ]
                            ])))));
  }
}
