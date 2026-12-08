import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'widgets/foundation_metric_grid.dart';
import 'widgets/foundation_readiness_issue_filter.dart';
import 'foundation_dependency_panel.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

/// Read-only snapshot of academic relationships. No student records or content.
class FoundationInstitutionReadinessScreen extends StatelessWidget {
  const FoundationInstitutionReadinessScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'جاهزية الترحيل الأكاديمي',
      builder: (_) => _FoundationInstitutionReadinessScreenBody());
}

class _FoundationInstitutionReadinessScreenBody extends StatefulWidget {
  const _FoundationInstitutionReadinessScreenBody();

  @override
  State<_FoundationInstitutionReadinessScreenBody> createState() =>
      _ReadinessState();
}

class _ReadinessState extends FoundationInstitutionAdminState<
    _FoundationInstitutionReadinessScreenBody> {
  Map<String, dynamic>? report;
  String filter = 'all', query = '';
  int scanGeneration = 0;
  @override
  void clearData() {
    report = null;
    filter = 'all';
    query = '';
    scanGeneration++;
  }

  Future<void> scan() => run(() async {
        setState(clearData);
        final requested = institution.text.trim();
        final result = await call(
            'foundationInstitutionReadiness', {'institutionId': requested});
        if (!mounted || !same || institution.text.trim() != requested) return;
        if (result['scope'] != 'academic_structure_metadata_only' ||
            result['institutionId'] != requested) {
          throw const FormatException('Invalid readiness scope');
        }
        setState(() => report = result);
      });
  static const labels = <String, String>{
    'catalog': 'الهيكل الأكاديمي',
    'weeks': 'الأسابيع',
    'schedules': 'الجداول اليومية',
    'competencies': 'المهارات والكفاءات',
    'prerequisites': 'المتطلبات السابقة',
    'unitGates': 'إتاحة الوحدات',
    'assets': 'بيانات المرفقات',
    'graph': 'علاقات الاعتماد',
    'quizzes': 'الاختبارات التدريبية',
    'assignments': 'الواجبات التدريبية',
    'exams': 'الاختبارات الرسمية',
  };
  @override
  Widget build(BuildContext context) {
    final r = report;
    final counts = r?['counts'] is Map
        ? Map<String, dynamic>.from(r!['counts'] as Map)
        : <String, dynamic>{};
    final issues = r?['issues'] is List
        ? (r!['issues'] as List).whereType<Map>().toList()
        : <Map>[];
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
          appBar: AcademyAppBar(title: const Text('جاهزية الترحيل الأكاديمي')),
          body: !same
              ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.fact_check_outlined),
                          title: Text('فحص متسق للهيكل الأكاديمي'),
                          subtitle: Text(
                              'قراءة فقط من عشرة أقسام. لا ينقل الطلاب أو الدرجات أو الوسائط، ولا ينفذ الاستعادة.'))),
                  institutionField(),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                      onPressed: busy ? null : scan,
                      icon: const Icon(Icons.search),
                      label: const Text('فحص الجاهزية')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (r != null) ...[
                    if (r['dependencyPlan'] is Map)
                      FoundationDependencyPanel(
                          plan: r['dependencyPlan'] as Map, labels: labels),
                    FoundationMetricGrid(metrics: [
                      FoundationMetric(
                          title: 'المشكلات المكتشفة',
                          value: '${r['issueCount']}',
                          icon: Icons.rule,
                          warning: r['issueCount'] != 0),
                      FoundationMetric(
                          title: 'السجلات المفحوصة',
                          value: '${r['scannedCount']}',
                          icon: Icons.inventory_2_outlined),
                      FoundationMetric(
                          title: 'غير صالحة',
                          value: '${r['invalidCount']}',
                          icon: Icons.warning_amber,
                          warning: r['invalidCount'] != 0),
                    ]),
                    Text(r['ready'] == true
                        ? 'لم تظهر مشكلات ضمن نطاق الفحص المحدد.'
                        : 'توجد مشكلات تحتاج مراجعة قبل الترحيل.'),
                    for (final entry in counts.entries)
                      Card(
                          child: ListTile(
                              title: Text(labels[entry.key] ?? entry.key),
                              trailing: Text('${entry.value}'))),
                    const SizedBox(height: 12),
                    FoundationReadinessIssueFilter(
                        key: ValueKey(scanGeneration),
                        issues: issues,
                        labels: labels,
                        section: filter,
                        query: query,
                        onSection: (v) => setState(() => filter = v),
                        onQuery: (v) => setState(() => query = v),
                        truncated: r['issuesTruncated'] == true),
                    const Text(
                        'بصمة الفحص للمقارنة فقط، وليست تفويضًا للترحيل.'),
                    SelectableText('${r['fingerprint']}'),
                  ],
                ]),
        ));
  }
}
