import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'widgets/educational_tools_header.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/home/home_doctor.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../workspace/study_workspace.dart';

class HomeDoctorScreen extends StatefulWidget {
  const HomeDoctorScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeDoctorScreen> createState() => _HomeDoctorScreenState();
}

class _HomeDoctorScreenState extends State<HomeDoctorScreen> {
  List<Map<String, String>> checks = [];
  String severityFilter = 'all';
  String searchText = '';
  @override
  void initState() {
    super.initState();
    _run();
  }

  void _run() {
    final sources = <String, List<Map<String, dynamic>>>{};
    final failures = <String, String>{};
    for (final key in HomeDoctor.keys) {
      try {
        sources[key] = widget.store.readRecords(key);
      } catch (e) {
        failures[key] = e.toString();
      }
    }
    checks = HomeDoctor.inspect(sources, readErrors: failures);
  }

  @override
  Widget build(BuildContext context) {
    final errors = checks.where((e) => e['severity'] == 'error').length;
    final warnings = checks.where((e) => e['severity'] == 'warning').length;
    final filtered = checks.where((check) {
      final matchesSeverity =
          severityFilter == 'all' || check['severity'] == severityFilter;
      final q = searchText.trim().toLowerCase();
      return matchesSeverity &&
          (q.isEmpty ||
              (check['title'] ?? '').toLowerCase().contains(q) ||
              (check['detail'] ?? '').toLowerCase().contains(q));
    }).toList();
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('صحة أنظمة الرئيسية'), actions: [
          IconButton(
              tooltip: 'إعادة الفحص',
              onPressed: () => setState(_run),
              icon: const Icon(Icons.refresh))
        ]),
        body: HorizonListView.children(
            padding: const EdgeInsets.all(16),
            children: [
              EducationalToolsHeader(
                  title: 'صحة البيانات',
                  icon: Icons.health_and_safety_outlined,
                  description:
                      'تدقيق محلي للبيانات دون حذف أو تعديل أو إصلاح تلقائي.',
                  countLabel:
                      '${checks.length} فحوص • $errors أخطاء • $warnings تحذيرات'),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  onChanged: (value) => setState(() => searchText = value),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'البحث في نتائج الفحص',
                      border: OutlineInputBorder())),
              const SizedBox(height: 10),
              EducationalToolsActions(children: [
                for (final entry in const <String, String>{
                  'all': 'جميع النتائج',
                  'error': 'الأخطاء',
                  'warning': 'التحذيرات',
                  'ok': 'السليمة',
                }.entries)
                  ChoiceChip(
                      label: Text(entry.value),
                      selected: severityFilter == entry.key,
                      onSelected: (_) =>
                          setState(() => severityFilter = entry.key)),
              ]),
              const SizedBox(height: 8),
              Text('${filtered.length} نتائج مطابقة'),
              OutlinedButton.icon(
                  icon: const Icon(Icons.copy_all_outlined),
                  label: const Text('نسخ تقرير الفحص'),
                  onPressed: () async {
                    final report = [
                      'تقرير صحة البيانات — ${DateTime.now().toIso8601String()}',
                      'إجمالي الفحوص: ${checks.length}، أخطاء: $errors، تحذيرات: $warnings',
                      for (final row in checks)
                        '[${row['severity']}] ${row['title']}: ${row['detail']}',
                    ].join('\n');
                    await Clipboard.setData(ClipboardData(text: report));
                    if (mounted) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content:
                              Text('تم نسخ تقرير الفحص دون تعديل البيانات')));
                    }
                  }),
              HorizonNotice(
                  icon: errors == 0
                      ? Icons.verified_outlined
                      : Icons.report_problem_outlined,
                  title: errors == 0
                      ? 'الفحص البنيوي دون أخطاء ظاهرة'
                      : 'هناك مصادر تحتاج إلى مراجعة',
                  body:
                      '${checks.length} فحوص • $errors أخطاء • $warnings ملاحظات — الفحص محلي للبيانات فقط؛ ليس بديلاً عن flutter analyze أو اختبار الهاتف.',
                  isError: errors != 0),
              const SizedBox(height: 10),
              if (filtered.isEmpty)
                const EducationalToolsEmptyState(
                    title: 'لا توجد نتائج مطابقة',
                    message: 'جرّب تغيير البحث أو مستوى الخطورة.',
                    icon: Icons.search_off_outlined),
              for (final issue in filtered)
                HorizonListRow(
                    leading: Icon(
                        issue['severity'] == 'ok'
                            ? Icons.check_circle_outline
                            : issue['severity'] == 'warning'
                                ? Icons.info_outline
                                : Icons.error_outline,
                        color: issue['severity'] == 'ok'
                            ? Colors.green
                            : issue['severity'] == 'warning'
                                ? Colors.orange
                                : Theme.of(context).colorScheme.error),
                    title: Text(issue['title'] ?? ''),
                    subtitle: Text(issue['detail'] ?? '')),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => StudyWorkspace(store: widget.store))),
                  icon: const Icon(Icons.backup_outlined),
                  label: const Text('فتح مساحة العمل والنسخ الاحتياطي')),
              const SizedBox(height: 10),
              const Text(
                  'لا يقوم الفاحص بحذف أو تعديل أي بيانات، ولا يدعي إصلاح أخطاء التشغيل أو التنبيهات تلقائياً.'),
            ]));
  }
}
