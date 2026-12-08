import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'widgets/bounded_report_picker.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/administration/recovery_bundle/bundle_cycle_report.dart';
import '../../core/administration/recovery_bundle/bundle_cycle_timeline.dart';
import '../../core/administration/recovery_bundle/bundle_audit_report.dart';
import '../../core/administration/recovery_bundle/bundle_report_reconciliation.dart';
import 'widgets/bundle_reconciliation_panel.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationBundleCycleScreen extends StatelessWidget {
  const FoundationBundleCycleScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مراقبة دورة البيانات والوسائط',
      builder: (_) => _FoundationBundleCycleScreenBody());
}

class _FoundationBundleCycleScreenBody extends StatefulWidget {
  const _FoundationBundleCycleScreenBody();

  @override
  State<_FoundationBundleCycleScreenBody> createState() => _BundleCycleState();
}

class _BundleCycleState
    extends FoundationInstitutionAdminState<_FoundationBundleCycleScreenBody> {
  final project = TextEditingController();
  BundleCycleTimeline? timeline;
  BundleAuditReport? audit;
  String status = 'all', stage = 'all', query = '';
  int shown = 20, generation = 0;
  static const labels = {
    'all': 'كل المراحل',
    'snapshot': 'اللقطة الأكاديمية',
    'media': 'الوسائط',
    'primary': 'الحزمة الأساسية',
    'replica': 'الحزمة الثانية',
    'complete': 'اكتمال الدورة'
  };
  @override
  void clearData() {
    timeline = null;
    audit = null;
    status = 'all';
    stage = 'all';
    query = '';
    shown = 20;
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
            maxBytes: BundleCycleReport.maxBytes,
            maxFiles: BundleCycleTimeline.maxReports,
            active: active);
        if (picked == null || !active()) return;
        final value = BundleCycleTimeline.parse(picked, inst, source);
        if (mounted && same) setState(() => timeline = value);
      });
  Future<void> openAudit() => run(() async {
        final before = timeline,
            inst = institution.text.trim(),
            source = project.text.trim();
        if (before == null) return;
        setState(() => audit = null);
        bool active() =>
            mounted &&
            same &&
            before == timeline &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        final picked = await pickBoundedReports(
            maxBytes: BundleAuditReport.maxBytes, active: active);
        if (picked == null || !active()) return;
        final next = BundleAuditReport.parse(picked.single, inst, source);
        if (mounted && same && before == timeline) setState(() => audit = next);
      });
  Future<void> exportReview(List<BundleReconciliationRow> rows) =>
      run(() async {
        if (!same || rows.isEmpty) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ مطابقة تقارير الحزم CSV',
            fileName: 'shca_bundle_report_review.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes: Uint8List.fromList(
                utf8.encode(BundleReportReconciliation.csv(rows))));
      });
  Future<void> export(List<BundleCycleReport> rows) => run(() async {
        if (!same || rows.isEmpty) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ تقارير الحزم CSV',
            fileName: 'shca_bundle_cycles.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes:
                Uint8List.fromList(utf8.encode(BundleCycleTimeline.csv(rows))));
      });
  Future<void> copy(String id) async {
    if (!same) return;
    await Clipboard.setData(ClipboardData(text: id));
    if (mounted && same) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم نسخ معرف الدورة')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = timeline,
        visible = t?.filter(status, stage, query) ?? <BundleCycleReport>[];
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('مراقبة دورة البيانات والوسائط')),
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
                                      title: Text('تقارير محلية غير موقعة'),
                                      subtitle: Text(
                                          'يعرض تاريخ دورة الحزمة الموحدة بحسب التقارير فقط. لا يثبت وجود النسخ الحالية. لا تدخل كلمات المرور هنا.'))),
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
                                  label: const Text(
                                      'فتح تقارير الدورات (حتى 100)')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (t != null) ...[
                                OutlinedButton.icon(
                                    onPressed: busy ? null : openAudit,
                                    icon: const Icon(Icons.compare_arrows),
                                    label: const Text(
                                        'مطابقة الدورات مع تقرير فحص التخزين')),
                                if (audit != null)
                                  BundleReconciliationPanel(
                                      key: ValueKey(audit),
                                      rows: BundleReportReconciliation.compare(
                                          t.rows, audit!),
                                      checkedAt: audit!.checkedAt,
                                      onExport: busy ? null : exportReview),
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'إجمالي الدورات',
                                      value: '${t.rows.length}',
                                      icon: Icons.history),
                                  FoundationMetric(
                                      title: 'متحققة بحسب التقرير',
                                      value: '${t.count('verified')}',
                                      icon: Icons.verified_outlined),
                                  FoundationMetric(
                                      title: 'غير مكتملة',
                                      value: '${t.count('failed')}',
                                      icon: Icons.warning_amber,
                                      warning: t.count('failed') > 0)
                                ]),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    key: ValueKey(generation),
                                    decoration: const InputDecoration(
                                        labelText:
                                            'بحث بالمعرف أو التاريخ أو البصمة'),
                                    onChanged: (v) => setState(() {
                                          query = v;
                                          shown = 20;
                                        })),
                                Wrap(spacing: 8, children: [
                                  for (final option in const [
                                    ('all', 'الكل'),
                                    ('verified', 'متحققة'),
                                    ('failed', 'غير مكتملة')
                                  ])
                                    ChoiceChip(
                                        label: Text(option.$2),
                                        selected: status == option.$1,
                                        onSelected: (_) => setState(() {
                                              status = option.$1;
                                              shown = 20;
                                            }))
                                ]),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    key: ValueKey('stage_$generation'),
                                    initialValue: stage,
                                    decoration: const InputDecoration(
                                        labelText: 'مرحلة التشغيل'),
                                    items: [
                                      for (final e in labels.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) => setState(() {
                                          stage = v ?? 'all';
                                          shown = 20;
                                        })),
                                Text('النتائج: ${visible.length}'),
                                if (visible.isEmpty)
                                  const HorizonInlineEmpty(
                                      'لا توجد نتائج مطابقة'),
                                for (final r in visible.take(shown))
                                  Card(
                                      child: ExpansionTile(
                                          leading: Icon(
                                              r.status == 'verified'
                                                  ? Icons.verified_outlined
                                                  : Icons.warning_amber,
                                              color: r.status == 'verified'
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .error),
                                          title: Text(
                                              '${labels[r.stage]} • ${r.status == 'verified' ? 'متحققة' : 'غير مكتملة'}'),
                                          subtitle:
                                              Text('${r.started.toLocal()}'),
                                          children: [
                                        ListTile(
                                            title: const Text('معرف الدورة'),
                                            subtitle: SelectableText(r.runId),
                                            trailing: IconButton(
                                                onPressed: () => copy(r.runId),
                                                icon: const Icon(Icons.copy),
                                                tooltip: 'نسخ')),
                                        for (final item
                                            in BundleCycleReport.stages)
                                          ListTile(
                                              leading: Icon(BundleCycleReport
                                                              .stages
                                                              .indexOf(item) <
                                                          BundleCycleReport
                                                              .stages
                                                              .indexOf(
                                                                  r.stage) ||
                                                      r.stage == 'complete'
                                                  ? Icons.check_circle_outline
                                                  : item == r.stage
                                                      ? Icons.warning_amber
                                                      : Icons.pending_outlined),
                                              title: Text(labels[item]!)),
                                        ListTile(
                                            title: Text(
                                                'السجلات: ${r.records ?? '—'} • المرفقات: ${r.assets ?? '—'}'),
                                            subtitle: Text(
                                                'الانتهاء UTC: ${r.finished.toIso8601String()}')),
                                        if (r.bundleDigest != null)
                                          ListTile(
                                              title: const Text('بصمة الحزمة'),
                                              subtitle: SelectableText(
                                                  r.bundleDigest!)),
                                        if (r.fingerprint != null)
                                          ListTile(
                                              title:
                                                  const Text('بصمة البيانات'),
                                              subtitle: SelectableText(
                                                  r.fingerprint!)),
                                      ])),
                                if (visible.length > shown)
                                  OutlinedButton(
                                      onPressed: () =>
                                          setState(() => shown += 20),
                                      child: Text(
                                          'عرض المزيد (${visible.length - shown})')),
                                OutlinedButton.icon(
                                    onPressed: busy || visible.isEmpty
                                        ? null
                                        : () => export(visible),
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text(
                                        'تصدير النتائج المصفاة CSV')),
                              ],
                            ])))));
  }
}
