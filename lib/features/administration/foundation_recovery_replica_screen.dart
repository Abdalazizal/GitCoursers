import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'widgets/bounded_report_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/administration/recovery_replica/replica_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';

/// Reads only the operator's local report, never executes a copy or validates
/// actual archives. Both institution and project must match the selected scope.
class FoundationRecoveryReplicaScreen extends StatelessWidget {
  const FoundationRecoveryReplicaScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'النسخ الاحتياطية المستقلة',
      builder: (_) => _FoundationRecoveryReplicaScreenBody());
}

class _FoundationRecoveryReplicaScreenBody extends StatefulWidget {
  const _FoundationRecoveryReplicaScreenBody();

  @override
  State<_FoundationRecoveryReplicaScreenBody> createState() => _ReplicaState();
}

class _ReplicaState extends FoundationInstitutionAdminState<
    _FoundationRecoveryReplicaScreenBody> {
  final project = TextEditingController();
  ReplicaReport? report;
  String filter = 'all', query = '';
  int generation = 0;
  @override
  void clearData() {
    report = null;
    filter = 'all';
    query = '';
    generation++;
  }

  @override
  void dispose() {
    project.dispose();
    super.dispose();
  }

  Future<void> load() => run(() async {
        final inst = institution.text.trim(), source = project.text.trim();
        setState(clearData);
        bool active() =>
            mounted &&
            same &&
            inst == institution.text.trim() &&
            source == project.text.trim();
        final picked = await pickBoundedReports(
            maxBytes: ReplicaReport.maxBytes, active: active);
        if (picked == null || !active()) return;
        final next = ReplicaReport.parse(picked.single, inst, source);
        if (mounted && same) setState(() => report = next);
      });
  @override
  Widget build(BuildContext context) {
    final r = report;
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('النسخ الاحتياطية المستقلة'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: busy || !same ? null : load,
                      icon: const Icon(Icons.refresh_rounded))
                ]),
            body: !same
                ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Card(
                        child: ListTile(
                            leading: Icon(Icons.info_outline),
                            title: Text('مراجعة تقرير نسخ محلي'),
                            subtitle: Text(
                                'التقرير غير موقع، ولا يثبت وجود الملفات حاليًا أو استقلال القرص. تحقق من الأرشيفات باستخدام أداة recovery في جهاز مسؤول البنية التحتية.'))),
                    institutionField(),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: project,
                        enabled: !busy,
                        decoration: const InputDecoration(
                            labelText: 'معرف مشروع المصدر'),
                        onChanged: (_) => setState(clearData)),
                    FilledButton.icon(
                        onPressed: busy ? null : load,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('فتح تقرير النسخة الثانية')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (r != null) ...[
                      FoundationMetricGrid(metrics: [
                        FoundationMetric(
                            title: 'مطابقة حسب التقرير',
                            value: '${r.identical}',
                            icon: Icons.verified_outlined),
                        FoundationMetric(
                            title: 'غير موجودة حسب التقرير',
                            value: '${r.missing}',
                            icon: Icons.warning_amber,
                            warning: r.missing > 0),
                        FoundationMetric(
                            title: 'حجم الملفات بالميجابايت',
                            value: (r.bytes / 1000000).toStringAsFixed(2),
                            icon: Icons.storage)
                      ]),
                      Card(
                          child: ListTile(
                              title: const Text('بصمة الموافقة في التقرير'),
                              subtitle: SelectableText(r.approval),
                              trailing: IconButton(
                                  tooltip: 'نسخ البصمة',
                                  onPressed: () => Clipboard.setData(
                                      ClipboardData(text: r.approval)),
                                  icon: const Icon(Icons.copy)))),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          key: ValueKey(generation),
                          decoration: const InputDecoration(
                              labelText: 'بحث باسم الأرشيف أو البصمة'),
                          onChanged: (v) => setState(() => query = v)),
                      Wrap(spacing: 8, children: [
                        for (final f in const [
                          ('all', 'الكل'),
                          ('identical', 'مطابقة'),
                          ('missing', 'مفقودة')
                        ])
                          ChoiceChip(
                              label: Text(f.$2),
                              selected: filter == f.$1,
                              onSelected: (_) => setState(() => filter = f.$1))
                      ]),
                      for (final e in r.entries.where((e) =>
                          (filter == 'all' || e.state == filter) &&
                          (e.name.contains(query.trim().toLowerCase()) ||
                              e.sha256.contains(query.trim().toLowerCase()))))
                        Card(
                            child: ListTile(
                                leading: Icon(e.state == 'identical'
                                    ? Icons.check_circle_outline
                                    : Icons.pending_outlined),
                                title: Text(e.state == 'identical'
                                    ? 'مطابقة بحسب التقرير'
                                    : 'لم توجد في الوجهة'),
                                subtitle: SelectableText(
                                    '${e.name}\nSHA-256: ${e.sha256}\n${e.bytes} bytes'))),
                      OutlinedButton(
                          onPressed: busy ? null : () => setState(clearData),
                          child: const Text('إغلاق التقرير')),
                    ]
                  ])));
  }
}
