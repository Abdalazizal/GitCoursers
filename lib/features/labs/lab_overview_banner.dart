import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_charts.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/labs/code_solutions.dart';
import '../../core/labs/lab_workflow.dart';
import '../../core/storage/local_store.dart';

/// A real, read-only dashboard on top of the existing functional laboratory
/// tabs. Unlike the visual reference image, it never asserts a simulated
/// network exists, a script ran, or an attempt passed automatic grading.
class LabOverviewBanner extends StatelessWidget {
  const LabOverviewBanner({super.key, required this.store});
  final LocalStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store.revision,
        builder: (context, _) => LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1120;
          List<Map<String, dynamic>> solutions;
          List<Map<String, dynamic>> attempts;
          List<Map<String, dynamic>> submissions;
          try {
            solutions = store.readRecords(CodeSolutions.key);
            attempts = store.readRecords(LabWorkflow.attemptsKey);
            submissions = store.readRecords(LabWorkflow.submissionsKey);
          } catch (_) {
            return const Padding(
                padding: EdgeInsets.all(12),
                child: HorizonEmptyState(
                    icon: Icons.error_outline,
                    title: 'تعذر قراءة إحصاءات المختبر',
                    body:
                        'سجلاتك محفوظة؛ لن تُعرض أرقام بديلة أو تُستبدل البيانات.'));
          }
          final activeSolutions =
              solutions.where((s) => s['archived'] != true).length;
          final passed = attempts.where((a) => a['outcome'] == 'passed').length;
          final failed = attempts.where((a) => a['outcome'] == 'failed').length;
          final skipped =
              attempts.where((a) => a['outcome'] == 'skipped').length;
          final pending = submissions
              .where((a) =>
                  a['status'] == LabWorkflow.pendingReview ||
                  a['state'] == LabWorkflow.pendingReview)
              .length;
          return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (wide)
                      const HorizonHero(
                          title: 'المختبرات التفاعلية',
                          subtitle:
                              'محرر الحلول • محاكاة محلية • مراجعة بشرية • سجل المحاولات',
                          icon: Icons.science_outlined)
                    else
                      const Row(children: [
                        Icon(Icons.science_outlined),
                        SizedBox(width: 8),
                        Expanded(
                            child: Text(
                                'مساحة المختبرات — النتائج مأخوذة من بيانات الجهاز'))
                      ]),
                    const SizedBox(height: 9),
                    if (wide)
                      Row(children: [
                        Expanded(
                            child: _LabMetric(
                                label: 'الحلول النشطة',
                                count: activeSolutions,
                                icon: Icons.code_rounded)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: _LabMetric(
                                label: 'المحاولات المسجلة',
                                count: attempts.length,
                                icon: Icons.history_rounded)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: _LabMetric(
                                label: 'تسليمات بانتظار المراجعة',
                                count: pending,
                                icon: Icons.fact_check_outlined)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: HorizonPanel(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                              Text('حالات المحاولات',
                                  style:
                                      Theme.of(context).textTheme.labelMedium),
                              HorizonBarChart(items: [
                                HorizonBarItem(
                                    label: 'نجاح مسجل', value: passed),
                                HorizonBarItem(
                                    label: 'غير ناجحة', value: failed),
                                HorizonBarItem(
                                    label: 'متجاوزة', value: skipped),
                              ]),
                            ]))),
                      ])
                    else
                      HorizonFlow(spacing: 8, runSpacing: 2, children: [
                        HorizonInfoChip(
                            avatar: const Icon(Icons.code, size: 17),
                            label: Text('الحلول: $activeSolutions')),
                        HorizonInfoChip(
                            avatar: const Icon(Icons.history, size: 17),
                            label: Text('المحاولات: ${attempts.length}')),
                        HorizonInfoChip(
                            avatar:
                                const Icon(Icons.assignment_outlined, size: 17),
                            label: Text('قيد المراجعة: $pending')),
                      ]),
                    if (wide)
                      Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                              'حالات المحاولات مسجلة محليًا ولا تعني تصحيح الشيفرة آليًا أو تشغيل شبكة حقيقية.',
                              style: Theme.of(context).textTheme.labelSmall)),
                  ]));
        }),
      );
}

class _LabMetric extends StatelessWidget {
  const _LabMetric(
      {required this.label, required this.count, required this.icon});
  final String label;
  final int count;
  final IconData icon;
  @override
  Widget build(BuildContext context) => HorizonPanel(
          child: Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$count',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w900)),
          Text(label,
              style: Theme.of(context).textTheme.labelSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ])),
      ]));
}
