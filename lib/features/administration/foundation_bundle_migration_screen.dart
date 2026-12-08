import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/administration/recovery_bundle/bundle_migration_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/bounded_report_picker.dart';
import 'widgets/bundle_migration_counts_card.dart';
import '../../core/administration/recovery_bundle/bundle_stage_report.dart';
import 'widgets/bundle_stage_report_card.dart';

class FoundationBundleMigrationScreen extends StatelessWidget {
  const FoundationBundleMigrationScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'استوديو مراجعة الترحيل',
      builder: (_) => _FoundationBundleMigrationScreenBody());
}

class _FoundationBundleMigrationScreenBody extends StatefulWidget {
  const _FoundationBundleMigrationScreenBody();

  @override
  State<_FoundationBundleMigrationScreenBody> createState() =>
      _MigrationState();
}

class _MigrationState extends FoundationInstitutionAdminState<
    _FoundationBundleMigrationScreenBody> {
  final source = TextEditingController(), target = TextEditingController();
  BundleMigrationReport? report;
  BundleStageReport? staged;
  bool conflictsOnly = false;
  @override
  void clearData() {
    report = null;
    staged = null;
    conflictsOnly = false;
  }

  @override
  void dispose() {
    source.dispose();
    target.dispose();
    super.dispose();
  }

  Future<void> open() => run(() async {
        final inst = institution.text.trim(),
            from = source.text.trim(),
            to = target.text.trim();
        bool active() =>
            mounted &&
            same &&
            inst == institution.text.trim() &&
            from == source.text.trim() &&
            to == target.text.trim();
        setState(() {
          report = null;
          conflictsOnly = false;
        });
        final files = await pickBoundedReports(
            maxBytes: BundleMigrationReport.maxBytes, active: active);
        if (files == null || !active()) return;
        final parsed =
            BundleMigrationReport.parse(files.single, inst, from, to);
        if (active()) setState(() => report = parsed);
      });
  Future<void> openStage() => run(() async {
        final inst = institution.text.trim(),
            from = source.text.trim(),
            to = target.text.trim();
        bool active() =>
            mounted &&
            same &&
            inst == institution.text.trim() &&
            from == source.text.trim() &&
            to == target.text.trim();
        setState(() => staged = null);
        final files = await pickBoundedReports(
            maxBytes: BundleStageReport.maxBytes, active: active);
        if (files == null || !active()) return;
        final parsed = BundleStageReport.parse(files.single, inst, from, to);
        if (active()) setState(() => staged = parsed);
      });
  Future<void> export() => run(() async {
        final r = report;
        if (r == null || !same) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'تصدير معاينة الترحيل',
            fileName: 'shca_migration_preview.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes: Uint8List.fromList(utf8.encode(r.csv())));
      });
  @override
  Widget build(BuildContext context) {
    final r = report;
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(title: const Text('استوديو مراجعة الترحيل')),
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
                                      leading: Icon(Icons.info_outline),
                                      title: Text('معاينة دون كتابة أو حذف'),
                                      subtitle: Text(
                                          'التقرير يقارن حزمتين مشفرتين في لحظة الفحص. البصمة تكشف التغيير العرضي وليست توقيعًا. لا يُعتمد ترحيل إنتاجي أو صلاحية حالية من هذه الشاشة.'))),
                              institutionField(),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: source,
                                  enabled: !busy,
                                  decoration: const InputDecoration(
                                      labelText: 'مشروع المصدر'),
                                  onChanged: (_) => setState(clearData)),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: target,
                                  enabled: !busy,
                                  decoration: const InputDecoration(
                                      labelText: 'مشروع الوجهة'),
                                  onChanged: (_) => setState(clearData)),
                              FilledButton.icon(
                                  onPressed: busy ? null : open,
                                  icon: const Icon(Icons.folder_open),
                                  label: const Text('فتح تقرير المعاينة')),
                              OutlinedButton.icon(
                                  onPressed: busy ? null : openStage,
                                  icon: const Icon(Icons.fact_check_outlined),
                                  label: const Text(
                                      'فتح تقرير إنشاء حزمة الترحيل المحلية')),
                              if (staged != null)
                                BundleStageReportCard(report: staged!, plan: r),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (r != null) ...[
                                Card(
                                    child: ListTile(
                                        leading: Icon(r.ready
                                            ? Icons.fact_check_outlined
                                            : Icons.warning_amber),
                                        title: Text(r.ready
                                            ? 'صالح للمراجعة غير التشغيلية بحسب التقرير'
                                            : 'توقف: توجد تعارضات أو مشاكل علاقات'),
                                        subtitle: Text(
                                            'المشكلات: ${r.issues ?? 'غير محسومة'} • التبعيات المعطلة: ${r.blocked ?? '—'} • موجات التبعيات: ${r.waves ?? '—'}\n${r.mediaConsistent ? 'توافق المرفقات بحسب التقرير' : 'تحتاج المرفقات مراجعة'}'))),
                                BundleMigrationCountsCard(
                                    title: 'السجلات الأكاديمية',
                                    counts: r.records),
                                BundleMigrationCountsCard(
                                    title: 'الوسائط المنشورة', counts: r.media),
                                SwitchListTile(
                                    value: conflictsOnly,
                                    onChanged: (v) =>
                                        setState(() => conflictsOnly = v),
                                    title: const Text(
                                        'عرض الأقسام ذات التعارضات فقط')),
                                for (final e in r.sections.entries.where((e) =>
                                    !conflictsOnly || e.value.conflict > 0))
                                  Card(
                                      child: ListTile(
                                          title: Text(BundleMigrationReport
                                              .sectionLabels[e.key]!),
                                          subtitle: Text(
                                              'إضافة ${e.value.add} • مطابقة ${e.value.match} • تعارض ${e.value.conflict} • محفوظة ${e.value.retain}'))),
                                Card(
                                    child: ExpansionTile(
                                        title:
                                            const Text('بصمات المصدر والوجهة'),
                                        children: [
                                      ListTile(
                                          title: const Text('المصدر'),
                                          subtitle: SelectableText(
                                              '${r.sourceDigest}\n${r.sourceFingerprint}')),
                                      ListTile(
                                          title: const Text('الوجهة'),
                                          subtitle: SelectableText(
                                              '${r.targetDigest}\n${r.targetFingerprint}')),
                                      ListTile(
                                          title: const Text('بصمة التقرير'),
                                          subtitle: SelectableText(r.digest))
                                    ])),
                                OutlinedButton.icon(
                                    onPressed: busy ? null : export,
                                    icon: const Icon(Icons.download_outlined),
                                    label:
                                        const Text('تصدير ملخص الأقسام CSV')),
                              ]
                            ])))));
  }
}
