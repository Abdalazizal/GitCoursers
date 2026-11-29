import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_walk_result.dart';

class AcademyRecommendationWalkResults extends StatelessWidget {
  final AcademyRecommendationWalkResult result;
  const AcademyRecommendationWalkResults({super.key, required this.result});
  @override
  Widget build(BuildContext context) {
    final stage = result.stage;
    if (stage == null) return const SizedBox.shrink();
    final label = const {
          'cohorts': 'فحص صفحة الشعب',
          'programs': 'فحص صفحة البرامج',
          'courses': 'فحص صفحة الدورات',
          'progress': 'تحليل صفحة الدروس',
          'complete': 'نهاية الجولة'
        }[stage] ??
        'خطوة';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: Theme.of(context).textTheme.titleMedium),
      if (result.status == 'unavailable')
        const Text(
            'تعذر الوصول أو التحقق من هذه الدورة. احتسبت ضمن الحالات غير المتاحة.'),
      if (result.items.isEmpty)
        const Text('لا توصيات في هذه الخطوة. هذا لا يعني اكتمال التعلم.'),
      Text('توصيات هذه الخطوة: ${result.items.length}'),
      const Text(
          'تُجمع التوصيات في قائمة العرض أسفل الشاشة فقط؛ لا تُحفظ محتوياتها في سجل المهمة.')
    ]);
  }
}
