import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/administration/recovery_bundle/policy_history_archive_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/bounded_report_picker.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationPolicyHistoryArchiveScreen extends StatelessWidget {
  const FoundationPolicyHistoryArchiveScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'أرشيف السياسات ومراجعاتها',
      builder: (_) => _FoundationPolicyHistoryArchiveScreenBody());
}

class _FoundationPolicyHistoryArchiveScreenBody extends StatefulWidget {
  const _FoundationPolicyHistoryArchiveScreenBody();

  @override
  State<_FoundationPolicyHistoryArchiveScreenBody> createState() =>
      _ArchiveState();
}

class _ArchiveState extends FoundationInstitutionAdminState<
    _FoundationPolicyHistoryArchiveScreenBody> {
  final project = TextEditingController();
  PolicyHistoryArchiveReport? report;
  bool nonEmpty = false;
  static const labels = {
    'catalog': 'دليل الاعتراف',
    'share': 'مشاركة الشهادات',
    'participation': 'المشاركة',
    'assistant': 'المساعد',
    'calendarPush': 'دفع التقويم',
    'recommendations': 'التوصيات',
    'catalogHistory': 'تاريخ الاعتراف',
    'shareHistory': 'تاريخ المشاركة',
    'participationHistory': 'تاريخ سياسات المشاركة',
    'assistantHistory': 'تاريخ المساعد',
    'recommendationHistory': 'تاريخ التوصيات',
    'policyBackups': 'نسخ السياسات',
    'recognitionBackups': 'نسخ الاعتراف'
  };
  @override
  void clearData() {
    report = null;
    nonEmpty = false;
  }

  @override
  void dispose() {
    project.dispose();
    super.dispose();
  }

  Future<void> load() => run(() async {
        final i = institution.text.trim(), p = project.text.trim();
        setState(clearData);
        bool active() =>
            mounted &&
            same &&
            i == institution.text.trim() &&
            p == project.text.trim();
        final files = await pickBoundedReports(
            maxBytes: PolicyHistoryArchiveReport.maxBytes, active: active);
        if (files == null || !active()) return;
        final parsed = PolicyHistoryArchiveReport.parse(files.single, i, p);
        if (active()) setState(() => report = parsed);
      });
  Future<void> copy(String text) async {
    if (!same) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted && same) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم النسخ')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('أرشيف السياسات ومراجعاتها'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: busy || !same ? null : load,
                      icon: const Icon(Icons.refresh_rounded))
                ]),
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
                                      title: Text('أرشيف مشفر مستقل'),
                                      subtitle: Text(
                                          'يشمل 13 قسمًا محددًا، ولا يشمل الحسابات أو أسرارها أو التفويضات. تقرير محلي غير موقع؛ لا يثبت سلامة الملفات الآن. الاستعادة على محاكي معزول فقط.'))),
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
                                  onPressed: busy ? null : load,
                                  icon: const Icon(Icons.folder_open),
                                  label: const Text('قراءة تقرير الأرشيف')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (r != null) ...[
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'السجلات',
                                      value: '${r.records}',
                                      icon: Icons.storage),
                                  FoundationMetric(
                                      title: 'الأقسام غير الفارغة',
                                      value:
                                          '${r.counts.values.where((v) => v > 0).length} / 13',
                                      icon: Icons.list_alt),
                                  FoundationMetric(
                                      title: 'الحجم المنطقي MiB',
                                      value: (r.encodedBytes / 1048576)
                                          .toStringAsFixed(2),
                                      icon: Icons.sd_storage)
                                ]),
                                SwitchListTile(
                                    title: const Text('إخفاء الأقسام الفارغة'),
                                    value: nonEmpty,
                                    onChanged: (v) =>
                                        setState(() => nonEmpty = v)),
                                for (final key
                                    in PolicyHistoryArchiveReport.sections)
                                  if (!nonEmpty || r.counts[key]! > 0)
                                    Card(
                                        child: ListTile(
                                            title: Text(labels[key] ?? key),
                                            trailing:
                                                Text('${r.counts[key]}'))),
                                ListTile(
                                    title: const Text('بصمة الأرشيف'),
                                    subtitle: SelectableText(r.fingerprint),
                                    trailing: IconButton(
                                        tooltip: 'نسخ البصمة',
                                        onPressed: () => copy(r.fingerprint),
                                        icon: const Icon(Icons.copy))),
                                ListTile(
                                    title: const Text('بصمة التقرير'),
                                    subtitle: SelectableText(r.planDigest),
                                    trailing: IconButton(
                                        tooltip: 'نسخ ملخص الخطة',
                                        onPressed: () => copy(r.planDigest),
                                        icon: const Icon(Icons.copy))),
                                ListTile(
                                    title: const Text('وقت الفحص المسجل (UTC)'),
                                    subtitle:
                                        Text(r.checkedAt.toIso8601String())),
                                OutlinedButton(
                                    onPressed: () => setState(clearData),
                                    child: const Text('إغلاق التقرير'))
                              ]
                            ])))));
  }
}
