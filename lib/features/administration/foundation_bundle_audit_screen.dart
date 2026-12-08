import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'widgets/bounded_report_picker.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/administration/recovery_bundle/bundle_audit_report.dart';
import '../../core/administration/recovery_bundle/bundle_audit_side.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationBundleAuditScreen extends StatelessWidget {
  const FoundationBundleAuditScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مطابقة الحزم وإصلاح الفجوات',
      builder: (_) => _FoundationBundleAuditScreenBody());
}

class _FoundationBundleAuditScreenBody extends StatefulWidget {
  const _FoundationBundleAuditScreenBody();

  @override
  State<_FoundationBundleAuditScreenBody> createState() => _BundleAuditState();
}

class _BundleAuditState
    extends FoundationInstitutionAdminState<_FoundationBundleAuditScreenBody> {
  final project = TextEditingController();
  BundleAuditReport? report;
  String status = 'all', query = '';
  int generation = 0;
  static const labels = {
    'all': 'الكل',
    'matched': 'نسختان متطابقتان',
    'different': 'نسختان مختلفتان',
    'primary_only': 'الأساسية فقط',
    'replica_only': 'الثانوية فقط',
    'missing': 'النسختان مفقودتان',
    'review': 'تتطلب مراجعة'
  };
  static const sideLabels = {
    'verified': 'متحققة',
    'missing': 'غير موجودة',
    'invalid': 'غير صالحة أو تعذر التحقق',
    'budget': 'لم تُفحص بسبب حد الدفعة'
  };
  @override
  void clearData() {
    report = null;
    status = 'all';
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
        setState(clearData);
        bool active() =>
            mounted &&
            same &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        final picked = await pickBoundedReports(
            maxBytes: BundleAuditReport.maxBytes, active: active);
        if (picked == null || !active()) return;
        final value = BundleAuditReport.parse(picked.single, inst, source);
        if (mounted && same) setState(() => report = value);
      });
  Future<void> copy(String ids) async {
    if (!same) return;
    await Clipboard.setData(ClipboardData(text: ids));
    if (mounted && same) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('تم نسخ المعرفات فقط؛ لا تنفذ إصلاحًا من هنا')));
    }
  }

  Future<void> export(List<BundleAuditRow> rows) => run(() async {
        if (!same || rows.isEmpty) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ نتائج مطابقة الحزم CSV',
            fileName: 'shca_bundle_audit.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes:
                Uint8List.fromList(utf8.encode(BundleAuditReport.csv(rows))));
      });
  Widget side(String name, BundleAuditSide s) => ListTile(
      title: Text('$name — ${sideLabels[s.status]}'),
      subtitle: s.bundleDigest == null
          ? null
          : SelectableText(
              '${s.records} سجلًا • ${s.assets} مرفقًا\n${s.bundleDigest}'));
  @override
  Widget build(BuildContext context) {
    final r = report,
        visible = r?.filter(status, query) ?? <BundleAuditRow>[],
        p = visible
            .where((r) => r.status == 'primary_only')
            .map((r) => r.runId)
            .take(10)
            .join(' '),
        s = visible
            .where((r) => r.status == 'replica_only')
            .map((r) => r.runId)
            .take(10)
            .join(' ');
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('مطابقة الحزم وإصلاح الفجوات')),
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
                                      title: Text('مراجعة نتيجة فحص سابق'),
                                      subtitle: Text(
                                          'التقرير غير موقع وقد يكون قديمًا. أعد الفحص ومعاينة الإصلاح من جهاز مسؤول البنية التحتية قبل أي عملية. لا يوجد حذف أو استبدال تلقائي.'))),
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
                                  label: const Text('فتح تقرير المطابقة')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (r != null) ...[
                                Text(
                                    'وقت الفحص المذكور في التقرير: ${r.checkedAt.toIso8601String()}'),
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'الحزم المتطابقة',
                                      value: '${r.count('matched')}',
                                      icon: Icons.verified_outlined),
                                  FoundationMetric(
                                      title: 'نسخة واحدة متحققة',
                                      value:
                                          '${r.count('primary_only') + r.count('replica_only')}',
                                      icon: Icons.copy_outlined),
                                  FoundationMetric(
                                      title: 'غير متطابقة أو غير مكتملة',
                                      value:
                                          '${r.rows.length - r.count('matched')}',
                                      icon: Icons.warning_amber,
                                      warning: r.reviewRequired)
                                ]),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    key: ValueKey(generation),
                                    decoration: const InputDecoration(
                                        labelText:
                                            'بحث بمعرف الدورة أو البصمة'),
                                    onChanged: (v) =>
                                        setState(() => query = v)),
                                Wrap(spacing: 6, children: [
                                  for (final e in labels.entries)
                                    ChoiceChip(
                                        label: Text(e.value),
                                        selected: status == e.key,
                                        onSelected: (_) =>
                                            setState(() => status = e.key))
                                ]),
                                if (visible.isEmpty)
                                  const HorizonInlineEmpty(
                                      'لا توجد نتائج مطابقة'),
                                for (final row in visible)
                                  Card(
                                      child: ExpansionTile(
                                          title: Text(labels[row.status]!),
                                          subtitle: Text(row.runId),
                                          leading: Icon(row.status == 'matched'
                                              ? Icons.verified_outlined
                                              : Icons.warning_amber),
                                          children: [
                                        side('الأساسية', row.primary),
                                        side('الثانوية', row.replica),
                                        TextButton.icon(
                                            onPressed: () => copy(row.runId),
                                            icon: const Icon(Icons.copy),
                                            label:
                                                const Text('نسخ معرف الدورة'))
                                      ])),
                                HorizonFlow(spacing: 8, children: [
                                  OutlinedButton(
                                      onPressed:
                                          p.isEmpty ? null : () => copy(p),
                                      child: const Text(
                                          'نسخ أول 10 فجوات في الثانوية')),
                                  OutlinedButton(
                                      onPressed:
                                          s.isEmpty ? null : () => copy(s),
                                      child: const Text(
                                          'نسخ أول 10 فجوات في الأساسية'))
                                ]),
                                OutlinedButton.icon(
                                    onPressed: busy || visible.isEmpty
                                        ? null
                                        : () => export(visible),
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text(
                                        'تصدير النتائج المصفاة CSV')),
                              ]
                            ])))));
  }
}
