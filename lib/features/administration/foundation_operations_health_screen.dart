import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_operations_health.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';
import 'widgets/foundation_health_group_card.dart';

class FoundationOperationsHealthScreen extends StatelessWidget {
  const FoundationOperationsHealthScreen(
      {super.key, this.delegatedInstitution});

  final String? delegatedInstitution;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'المراقبة التشغيلية الموحدة',
      builder: (_) => _FoundationOperationsHealthScreenBody(
          delegatedInstitution: delegatedInstitution));
}

class _FoundationOperationsHealthScreenBody extends StatefulWidget {
  const _FoundationOperationsHealthScreenBody(
      {required this.delegatedInstitution});

  final String? delegatedInstitution;

  @override
  State<_FoundationOperationsHealthScreenBody> createState() => _HealthState();
}

class _HealthState extends FoundationInstitutionAdminState<
    _FoundationOperationsHealthScreenBody> {
  bool get delegated => widget.delegatedInstitution != null;
  @override
  void initState() {
    super.initState();
    if (delegated) institution.text = widget.delegatedInstitution!;
  }

  AcademyOperationsHealth? report;
  bool attentionOnly = false;
  @override
  void clearData() {
    report = null;
  }

  Future<void> load() => run(() async {
        setState(clearData);
        final inst = institution.text.trim();
        final raw = await call(
            delegated
                ? 'academyDelegatedOperationsHealth'
                : 'foundationOperationsHealth',
            {'institutionId': inst});
        final next = AcademyOperationsHealth.parse(raw, inst);
        setState(() => report = next);
      });
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('المراقبة التشغيلية الموحدة'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (delegated)
                    Card(
                        child: ListTile(
                            title: const Text('مراقبة مفوضة للقراءة فقط'),
                            subtitle: Text(widget.delegatedInstitution!)))
                  else
                    institutionField(),
                  FilledButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.monitor_heart_outlined),
                      label: const Text('فحص عدادات المؤسسة')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  const Text(
                      'عدادات مستقلة من السجلات المخزنة، وليست اختبارًا لتوافر الخوادم. لا تُعد الحالات المعلقة فشلًا تلقائيًا.'),
                  if (report != null) ...[
                    Text(
                        'وقت القراءة: ${DateTime.fromMillisecondsSinceEpoch(report!.observedAtMs).toLocal()}'),
                    if (report!.partial)
                      const Text('توجد مجموعات غير متاحة أو غير متطابقة.'),
                    SwitchListTile(
                        value: attentionOnly,
                        onChanged: (v) => setState(() => attentionOnly = v),
                        title:
                            const Text('عرض المجموعات التي تحتاج مراجعة فقط')),
                    LayoutBuilder(builder: (context, c) {
                      final entries = report!.groups.entries
                          .where((e) =>
                              !attentionOnly ||
                              e.value.attention == null ||
                              e.value.attention! > 0)
                          .toList();
                      if (entries.isEmpty) {
                        return const HorizonInlineEmpty(
                            'لا توجد مجموعات تحتاج مراجعة وفق العدادات الحالية.');
                      }
                      final width = c.maxWidth >= 760
                          ? (c.maxWidth - 12) / 2
                          : c.maxWidth;
                      return Wrap(spacing: 12, runSpacing: 8, children: [
                        for (final e in entries)
                          SizedBox(
                              width: width,
                              child: FoundationHealthGroupCard(
                                  name: AcademyOperationsHealth.domains[e.key]!,
                                  group: e.value))
                      ]);
                    })
                  ]
                ])));
}
