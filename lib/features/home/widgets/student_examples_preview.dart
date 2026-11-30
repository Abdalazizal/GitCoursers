import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// UI documentation examples. They are never written into Hive, analytics,
/// study-plan or assessment histories. This is not a demo account.
class StudentExamplesPreview extends StatefulWidget {
  const StudentExamplesPreview({super.key});
  @override
  State<StudentExamplesPreview> createState() => _StudentExamplesPreviewState();
}

class _StudentExamplesPreviewState extends State<StudentExamplesPreview> {
  bool visible = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AcademyCard(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.auto_awesome_outlined, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text('معاينة أمثلة تعليمية',
                            style: Theme.of(context).textTheme.titleMedium)),
                    TextButton.icon(
                        onPressed: () => setState(() => visible = !visible),
                        icon: Icon(
                            visible ? Icons.visibility_off : Icons.visibility),
                        label: Text(visible ? 'إخفاء الأمثلة' : 'عرض الأمثلة')),
                  ]),
                  if (visible) ...[
                    const HorizonNotice(
                        icon: Icons.science_outlined,
                        title: 'بيانات توضيحية فقط — لا تدخل في نتائجك',
                        body:
                            'هذه أمثلة لأسلوب عرض محتوى الأقسام، ولا تُحفظ ضمن الدروس أو الاختبارات أو الإنجازات.'),
                    const SizedBox(height: 9),
                    Wrap(spacing: 9, runSpacing: 9, children: const [
                      _ExampleTile(
                          title: 'مثال درس',
                          subtitle: 'مقدمة في الذكاء الاصطناعي',
                          icon: Icons.menu_book_outlined),
                      _ExampleTile(
                          title: 'مثال مهمة',
                          subtitle: 'مراجعة 10 مسائل من الجبر',
                          icon: Icons.task_alt_outlined),
                      _ExampleTile(
                          title: 'مثال تقييم',
                          subtitle: 'اختبار قصير في أساسيات البرمجة',
                          icon: Icons.quiz_outlined),
                    ]),
                  ],
                ])));
  }
}

class _ExampleTile extends StatelessWidget {
  const _ExampleTile(
      {required this.title, required this.subtitle, required this.icon});
  final String title, subtitle;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
      width: 230,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
          border: Border.all(
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: .27)),
          borderRadius: AcademyDesignMetrics.scaled(context, 14)),
      child: Row(children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.bold)),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        ]))
      ]));
}
