import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/bounded_report_picker.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/administration/recovery_cycle/cycle_report.dart';
import '../../core/administration/recovery_cycle/cycle_timeline.dart';
import '../../core/administration/recovery_cycle/cycle_timeline_csv.dart';
import 'widgets/recovery_cycle_status_tile.dart';
import 'widgets/foundation_metric_grid.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/recovery_cycle_inventory_card.dart';

class FoundationRecoveryCycleScreen extends StatelessWidget {
  const FoundationRecoveryCycleScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مراقبة دورة النسخ المؤسسية',
      builder: (_) => _FoundationRecoveryCycleScreenBody());
}

class _FoundationRecoveryCycleScreenBody extends StatefulWidget {
  const _FoundationRecoveryCycleScreenBody();

  @override
  State<_FoundationRecoveryCycleScreenBody> createState() => _CycleState();
}

class _CycleState extends FoundationInstitutionAdminState<
    _FoundationRecoveryCycleScreenBody> {
  final project = TextEditingController();
  RecoveryCycleReport? report;
  RecoveryCycleTimeline? timeline;
  String filter = 'all', query = '';
  int shown = 20, generation = 0;
  @override
  void clearData() {
    report = null;
    timeline = null;
    filter = 'all';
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
            maxBytes: RecoveryCycleReport.maxBytes,
            maxFiles: RecoveryCycleTimeline.maxReports,
            active: active);
        if (picked == null || !active()) return;
        final parsed = RecoveryCycleTimeline.parse(picked, inst, source);
        if (mounted && same) {
          setState(() {
            timeline = parsed;
            report = parsed.rows.first;
          });
        }
      });
  Future<void> export() => run(() async {
        final t = timeline;
        if (t == null) return;
        final rows = t.filter(filter, query);
        if (rows.isEmpty) return;
        final bytes = Uint8List.fromList(
            utf8.encode(RecoveryCycleTimelineCsv.encode(rows)));
        if (!same || !mounted) return;
        await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ التقارير المعروضة CSV',
            fileName: 'shca_recovery_cycles.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes: bytes);
      });
  @override
  Widget build(BuildContext context) {
    final r = report,
        t = timeline,
        visible = t?.filter(filter, query) ?? <RecoveryCycleReport>[];
    const labels = {
      'snapshot': 'قراءة السجلات',
      'primary': 'النسخة الأساسية',
      'replica': 'النسخة الثانية',
      'inventory': 'الجرد والسياسة',
      'complete': 'انتهاء الدورة'
    };
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('مراقبة دورة النسخ المؤسسية')),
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
                                      title: Text('تقرير محلي غير موقع'),
                                      subtitle: Text(
                                          'يعرض نتائج تشغيل سابقة بحسب التقرير فقط. لا يتصل بالأقراص ولا يثبت وجود النسخ حاليًا. لا تحفظ كلمات المرور في التطبيق.'))),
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
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'دورات بحسب التقارير',
                                      value: '${t.rows.length}',
                                      icon: Icons.history),
                                  FoundationMetric(
                                      title: 'متحققة',
                                      value: '${t.count('verified')}',
                                      icon: Icons.verified_outlined),
                                  FoundationMetric(
                                      title: 'تحتاج مراجعة',
                                      value: '${t.count('review_required')}',
                                      icon: Icons.warning_amber),
                                  FoundationMetric(
                                      title: 'غير مكتملة',
                                      value: '${t.count('failed')}',
                                      icon: Icons.error_outline,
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
                                            'بحث بالتاريخ أو البصمة أو المعرف'),
                                    onChanged: (v) => setState(() {
                                          query = v;
                                          shown = 20;
                                          final matching =
                                              timeline!.filter(filter, query);
                                          report = matching.isEmpty
                                              ? null
                                              : matching.first;
                                        })),
                                Wrap(spacing: 8, children: [
                                  for (final f in const [
                                    ('all', 'الكل'),
                                    ('verified', 'متحققة'),
                                    ('review_required', 'مراجعة'),
                                    ('failed', 'غير مكتملة')
                                  ])
                                    ChoiceChip(
                                        label: Text(f.$2),
                                        selected: filter == f.$1,
                                        onSelected: (_) => setState(() {
                                              filter = f.$1;
                                              shown = 20;
                                              final matching = timeline!
                                                  .filter(filter, query);
                                              report = matching.isEmpty
                                                  ? null
                                                  : matching.first;
                                            }))
                                ]),
                                for (final item in visible.take(shown))
                                  RecoveryCycleStatusTile(
                                      report: item,
                                      selected: r?.runId == item.runId,
                                      onOpen: () =>
                                          setState(() => report = item)),
                                if (visible.length > shown)
                                  OutlinedButton(
                                      onPressed: () =>
                                          setState(() => shown += 20),
                                      child: Text(
                                          'عرض المزيد (${visible.length - shown})')),
                                OutlinedButton.icon(
                                    onPressed:
                                        busy || visible.isEmpty ? null : export,
                                    icon: const Icon(
                                        Icons.file_download_outlined),
                                    label: const Text(
                                        'تصدير التقارير المصفاة CSV')),
                              ],
                              if (r != null) ...[
                                Card(
                                    child: ListTile(
                                        leading: Icon(r.status == 'verified'
                                            ? Icons.verified_outlined
                                            : Icons.warning_amber),
                                        title: Text(switch (r.status) {
                                          'verified' =>
                                            'الدورة متحققة بحسب التقرير',
                                          'review_required' =>
                                            'الدورة اكتملت والسياسة تتطلب مراجعة',
                                          _ => 'الدورة غير مكتملة'
                                        }),
                                        subtitle: SelectableText(
                                            'المرحلة: ${labels[r.stage]}\n${r.started.toLocal()} — ${r.finished.toLocal()}\n${r.runId}'))),
                                for (final stage in RecoveryCycleReport.stages)
                                  ListTile(
                                      leading: Icon(RecoveryCycleReport.stages
                                                      .indexOf(stage) <
                                                  RecoveryCycleReport.stages
                                                      .indexOf(r.stage) ||
                                              r.stage == 'complete'
                                          ? Icons.check_circle_outline
                                          : stage == r.stage
                                              ? Icons.warning_amber
                                              : Icons.pending_outlined),
                                      title: Text(labels[stage]!)),
                                if (r.archive != null)
                                  Card(
                                      child: ListTile(
                                          title: Text(
                                              'النسخة الأساسية: ${r.archive!.records} سجلًا'),
                                          subtitle:
                                              SelectableText(r.archive!.file))),
                                if (r.replica != null)
                                  Card(
                                      child: ListTile(
                                          title:
                                              const Text('بصمة النسخة الثانية'),
                                          subtitle: SelectableText(
                                              r.replica!.sha256))),
                                if (r.primary != null)
                                  RecoveryCycleInventoryCard(
                                      title: 'جرد التخزين الأساسي',
                                      value: r.primary!),
                                if (r.secondary != null)
                                  RecoveryCycleInventoryCard(
                                      title: 'جرد التخزين الثاني',
                                      value: r.secondary!),
                                if (r.coverage != null)
                                  Card(
                                      child: ListTile(
                                          leading: Icon(
                                              r.coverage!.requiresReview
                                                  ? Icons.warning_amber
                                                  : Icons.compare_arrows),
                                          title: const Text(
                                              'مطابقة التغطية التاريخية'),
                                          subtitle: Text(
                                              'أسماء متحققة مشتركة: ${r.coverage!.matchingFiles}\nملفات في الأساسي فقط: ${r.coverage!.primaryOnlyFiles}\nملفات في الثاني فقط: ${r.coverage!.replicaOnlyFiles}\nبصمات في الأساسي فقط: ${r.coverage!.primaryOnlyFingerprints}\nبصمات في الثاني فقط: ${r.coverage!.replicaOnlyFingerprints}\nالمطابقة التاريخية للمحتوى والأسماء، وليست مطابقة بايتات كل الأرشيفات.'))),
                                OutlinedButton(
                                    onPressed:
                                        busy ? null : () => setState(clearData),
                                    child: const Text('إغلاق التقرير')),
                              ],
                            ])))));
  }
}
