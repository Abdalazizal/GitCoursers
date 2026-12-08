import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'foundation_enterprise_cycle_screen.dart';
import 'foundation_policy_history_archive_screen.dart';
import 'widgets/bounded_report_picker.dart';
import 'foundation_bundle_migration_screen.dart';
import 'foundation_bundle_retention_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/administration/recovery_bundle/bundle_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';
import 'foundation_bundle_cycle_screen.dart';
import 'foundation_bundle_audit_screen.dart';

class FoundationRecoveryBundleScreen extends StatelessWidget {
  const FoundationRecoveryBundleScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حزمة التعافي الموحدة',
      builder: (_) => _FoundationRecoveryBundleScreenBody());
}

class _FoundationRecoveryBundleScreenBody extends StatefulWidget {
  const _FoundationRecoveryBundleScreenBody();

  @override
  State<_FoundationRecoveryBundleScreenBody> createState() => _BundleState();
}

class _BundleState extends FoundationInstitutionAdminState<
    _FoundationRecoveryBundleScreenBody> {
  final project = TextEditingController();
  RecoveryBundleReport? report;
  @override
  void clearData() {
    report = null;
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
        final picked = await pickBoundedReports(
            maxBytes: RecoveryBundleReport.maxBytes, active: active);
        if (picked == null || !active()) return;
        final next = RecoveryBundleReport.parse(picked.single, i, p);
        if (mounted && same) setState(() => report = next);
      });
  Future<void> copy(String value) async {
    if (!same) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted && same) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم نسخ البصمة')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('حزمة التعافي الموحدة'),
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
                                      title: Text(
                                          'البيانات الأكاديمية ووسائط الدروس المنشورة'),
                                      subtitle: Text(
                                          'استعرض تقرير فحص محليًا. التقرير غير موقع ولا يثبت سلامة الملفات حاليًا. أعد التحقق من الحزمة على جهاز مسؤول البنية التحتية. لا تشمل الحزمة كل مجموعات البيانات أو وسائط المؤسسة.'))),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBundleCycleScreen())),
                                  icon: const Icon(Icons.timeline),
                                  label: const Text('تاريخ دورات الحزم')),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBundleAuditScreen())),
                                  icon: const Icon(Icons.compare_arrows),
                                  label: const Text('مقارنة الحزم')),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBundleMigrationScreen())),
                                  icon: const Icon(Icons.compare_arrows),
                                  label: const Text('معاينة ترحيل الحزم')),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBundleRetentionScreen())),
                                  icon: const Icon(Icons.rule),
                                  label: const Text('معاينة سياسة الاحتفاظ')),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationPolicyHistoryArchiveScreen())),
                                  icon: const Icon(Icons.policy_outlined),
                                  label:
                                      const Text('أرشيف السياسات ومراجعاتها')),
                              OutlinedButton.icon(
                                  onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationEnterpriseCycleScreen())),
                                  icon: const Icon(Icons.history),
                                  label: const Text(
                                      'دورات البيانات والوسائط والسياسات')),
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
                                  onPressed: busy ? null : load,
                                  icon: const Icon(Icons.folder_open),
                                  label: const Text('فتح تقرير الحزمة')),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (r != null) ...[
                                FoundationMetricGrid(metrics: [
                                  FoundationMetric(
                                      title: 'السجلات بحسب التقرير',
                                      value: '${r.records}',
                                      icon: Icons.storage),
                                  FoundationMetric(
                                      title: 'المرفقات المنشورة المطابقة',
                                      value: '${r.assets}',
                                      icon: Icons.attach_file),
                                  FoundationMetric(
                                      title: 'ملفات الأرشيف',
                                      value: '${r.files}',
                                      icon: Icons.lock_outline),
                                  FoundationMetric(
                                      title: 'حجم البيانات (MiB)',
                                      value: (r.bytes / 1048576)
                                          .toStringAsFixed(2),
                                      icon: Icons.sd_storage_outlined),
                                ]),
                                Card(
                                    child: ListTile(
                                        title: const Text(
                                            'بصمة البيانات الأكاديمية'),
                                        subtitle: SelectableText(r.fingerprint),
                                        trailing: IconButton(
                                            onPressed: () =>
                                                copy(r.fingerprint),
                                            tooltip: 'نسخ',
                                            icon: const Icon(Icons.copy)))),
                                Card(
                                    child: ListTile(
                                        title:
                                            const Text('بصمة الحزمة الموحدة'),
                                        subtitle:
                                            SelectableText(r.bundleDigest),
                                        trailing: IconButton(
                                            onPressed: () =>
                                                copy(r.bundleDigest),
                                            tooltip: 'نسخ',
                                            icon: const Icon(Icons.copy)))),
                                Card(
                                    child: ListTile(
                                        title: const Text(
                                            'تاريخ التحقق المذكور في التقرير (UTC)'),
                                        subtitle: Text(
                                            r.checkedAt.toIso8601String()))),
                                OutlinedButton(
                                    onPressed:
                                        busy ? null : () => setState(clearData),
                                    child: const Text('إغلاق التقرير')),
                              ]
                            ])))));
  }
}
