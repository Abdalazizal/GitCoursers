import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import '../../core/administration/recovery_bundle/enterprise_cycle_audit_report.dart';
import 'widgets/enterprise_cycle_audit_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/administration/recovery_bundle/enterprise_cycle_report.dart';
import '../../core/administration/recovery_bundle/enterprise_cycle_timeline.dart';
import '../../core/administration/recovery_bundle/bundle_cycle_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/bounded_report_picker.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationEnterpriseCycleScreen extends StatelessWidget {
  const FoundationEnterpriseCycleScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'دورات التعافي المؤسسية الشاملة',
      builder: (_) => _FoundationEnterpriseCycleScreenBody());
}

class _FoundationEnterpriseCycleScreenBody extends StatefulWidget {
  const _FoundationEnterpriseCycleScreenBody();

  @override
  State<_FoundationEnterpriseCycleScreenBody> createState() => _CycleState();
}

class _CycleState extends FoundationInstitutionAdminState<
    _FoundationEnterpriseCycleScreenBody> {
  final project = TextEditingController();
  EnterpriseCycleTimeline? timeline;
  Map<String, BundleCycleReport> academic = {};
  Map<String, EnterpriseCycleAuditReport> audits = {};
  String status = 'all', stage = 'all', query = '';
  int shown = 20, generation = 0;
  static const labels = {
    'all': 'كل المراحل',
    'academic': 'البيانات والوسائط',
    'policy': 'أرشيف السياسات',
    'replica': 'النسخة الثانية للسياسات',
    'complete': 'مكتملة'
  };
  @override
  void clearData() {
    timeline = null;
    academic = {};
    audits = {};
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
            maxBytes: EnterpriseCycleReport.maxBytes,
            maxFiles: EnterpriseCycleTimeline.maxReports,
            active: active);
        if (picked == null || !active()) return;
        final next = EnterpriseCycleTimeline.parse(picked, inst, source);
        if (active()) setState(() => timeline = next);
      });
  Future<void> reconcile() => run(() async {
        final current = timeline,
            inst = institution.text.trim(),
            source = project.text.trim();
        if (current == null) return;
        setState(() => academic = {});
        bool active() =>
            mounted &&
            same &&
            current == timeline &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        final files = await pickBoundedReports(
            maxBytes: BundleCycleReport.maxBytes,
            maxFiles: 100,
            active: active);
        if (files == null || !active()) return;
        final next = <String, BundleCycleReport>{};
        for (final f in files) {
          final r = BundleCycleReport.parse(f, inst, source);
          if (next.containsKey(r.runId)) {
            throw const FormatException('Duplicate academic run');
          }
          next[r.runId] = r;
        }
        if (active()) setState(() => academic = next);
      });
  Future<void> openAudit() => run(() async {
        final current = timeline,
            inst = institution.text.trim(),
            source = project.text.trim();
        if (current == null) return;
        setState(() => audits = {});
        bool active() =>
            mounted &&
            same &&
            current == timeline &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        final files = await pickBoundedReports(
            maxBytes: EnterpriseCycleAuditReport.maxBytes,
            maxFiles: 100,
            active: active);
        if (files == null || !active()) return;
        final next = <String, EnterpriseCycleAuditReport>{};
        for (final f in files) {
          final r = EnterpriseCycleAuditReport.parse(f, inst, source),
              old = next[r.runId];
          if (old != null &&
              r.checkedAt == old.checkedAt &&
              r.planDigest != old.planDigest) {
            throw const FormatException('Conflicting audit reports');
          }
          if (old == null || r.checkedAt.isAfter(old.checkedAt)) {
            next[r.runId] = r;
          }
        }
        if (active()) setState(() => audits = next);
      });
  Future<void> copy(String v) async {
    if (same) await Clipboard.setData(ClipboardData(text: v));
  }

  Widget archive(String title, EnterpriseArchiveSummary r) => ListTile(
      title: Text('$title: ${r.records} سجل'),
      subtitle: SelectableText(
          'البصمة: ${r.fingerprint}\nبصمة الأرشيف: ${r.digest}\n${(r.bytes / 1048576).toStringAsFixed(2)} MiB${r.assets == null ? "" : " • ${r.assets} مرفق"}'));
  @override
  Widget build(BuildContext context) {
    final rows = timeline?.rows ?? <EnterpriseCycleReport>[],
        visible =
            timeline?.filter(status, stage, query) ?? <EnterpriseCycleReport>[];
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('دورات التعافي المؤسسية الشاملة')),
            body: !same
                ? const Center(child: Text('تغير الحساب.'))
                : Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const Card(
                                  child: ListTile(
                                      leading: Icon(Icons.info_outline),
                                      title: Text(
                                          'تقارير البيانات والوسائط والسياسات'),
                                      subtitle: Text(
                                          'القراءات متتابعة وليست لقطة ذرية واحدة؛ التقارير غير موقعة ولا تثبت سلامة التخزين الحية.'))),
                              institutionField(),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: project,
                                  enabled: !busy,
                                  onChanged: (_) => setState(clearData),
                                  decoration: const InputDecoration(
                                      labelText: 'مشروع المصدر')),
                              FilledButton.icon(
                                  onPressed: busy ? null : open,
                                  icon: const Icon(Icons.folder_open),
                                  label: const Text(
                                      'فتح تقارير الدورات (حتى 100)')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (timeline != null) ...[
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'الدورات',
                                      value: '${rows.length}',
                                      icon: Icons.history),
                                  FoundationMetric(
                                      title: 'مكتملة بحسب التقرير',
                                      value:
                                          '${rows.where((r) => r.status == "verified").length}',
                                      icon: Icons.verified_outlined),
                                  FoundationMetric(
                                      title: 'غير مكتملة',
                                      value:
                                          '${rows.where((r) => r.status == "failed").length}',
                                      icon: Icons.warning_amber)
                                ]),
                                OutlinedButton.icon(
                                    onPressed: busy ? null : reconcile,
                                    icon: const Icon(Icons.compare_arrows),
                                    label: const Text(
                                        'مطابقة التقارير الأكاديمية المرتبطة')),
                                OutlinedButton.icon(
                                    onPressed: busy ? null : openAudit,
                                    icon: const Icon(Icons.fact_check_outlined),
                                    label: const Text(
                                        'قراءة تقارير فحص النسخ الثلاثية')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    key: ValueKey(generation),
                                    onChanged: (v) => setState(() {
                                          query = v;
                                          shown = 20;
                                        }),
                                    decoration: const InputDecoration(
                                        labelText:
                                            'بحث بالمعرف أو البصمة أو التاريخ')),
                                Wrap(spacing: 8, runSpacing: 4, children: [
                                  for (final s in const [
                                    ('all', 'الكل'),
                                    ('verified', 'مكتملة'),
                                    ('failed', 'غير مكتملة')
                                  ])
                                    ChoiceChip(
                                        label: Text(s.$2),
                                        selected: status == s.$1,
                                        onSelected: (_) => setState(() {
                                              status = s.$1;
                                              shown = 20;
                                            }))
                                ]),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    key: ValueKey('stage_$generation'),
                                    initialValue: stage,
                                    items: [
                                      for (final e in labels.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) => setState(() {
                                          stage = v ?? 'all';
                                          shown = 20;
                                        }),
                                    decoration: const InputDecoration(
                                        labelText: 'المرحلة')),
                                Text('${visible.length} نتيجة'),
                                for (final r in visible.take(shown))
                                  Card(
                                      child: ExpansionTile(
                                          title: Text(
                                              '${labels[r.stage]} • ${r.status == "verified" ? "متحققة" : "غير مكتملة"}'),
                                          subtitle:
                                              Text('${r.started.toLocal()}'),
                                          children: [
                                        ListTile(
                                            title: const Text('معرف الدورة'),
                                            subtitle: SelectableText(r.runId),
                                            trailing: IconButton(
                                                tooltip: 'نسخ معرّف التشغيل',
                                                onPressed: () => copy(r.runId),
                                                icon: const Icon(Icons.copy))),
                                        if (r.academic != null) ...[
                                          archive('البيانات الأكاديمية',
                                              r.academic!),
                                          ListTile(
                                              title: const Text(
                                                  'معرف الدورة الأكاديمية'),
                                              subtitle: SelectableText(
                                                  r.academic!.runId!)),
                                          if (academic.isNotEmpty)
                                            ListTile(
                                                leading: Icon(academic[r.academic!.runId] ==
                                                        null
                                                    ? Icons.help_outline
                                                    : EnterpriseCycleTimeline
                                                            .matchesAcademic(
                                                                r,
                                                                academic[r
                                                                    .academic!
                                                                    .runId]!)
                                                        ? Icons
                                                            .check_circle_outline
                                                        : Icons.warning_amber),
                                                title: Text(academic[r.academic!.runId] ==
                                                        null
                                                    ? 'التقرير المرتبط غير محمل'
                                                    : EnterpriseCycleTimeline
                                                            .matchesAcademic(
                                                                r,
                                                                academic[r
                                                                    .academic!
                                                                    .runId]!)
                                                        ? 'تطابق التقارير'
                                                        : 'اختلاف يحتاج مراجعة'))
                                        ],
                                        if (r.policy != null)
                                          archive('السياسات', r.policy!),
                                        if (audits[r.runId] != null)
                                          EnterpriseCycleAuditPanel(
                                              audit: audits[r.runId]!, cycle: r)
                                      ])),
                                if (visible.length > shown)
                                  OutlinedButton(
                                      onPressed: () =>
                                          setState(() => shown += 20),
                                      child: const Text('عرض المزيد'))
                              ]
                            ])))));
  }
}
