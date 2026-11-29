import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_walk_buffer.dart';
import 'academy_recommendation_item.dart';

class AcademyRecommendationWalkBufferPanel extends StatelessWidget {
  final AcademyRecommendationWalkBuffer buffer;
  final bool busy;
  final VoidCallback onClear;
  const AcademyRecommendationWalkBufferPanel(
      {super.key,
      required this.buffer,
      required this.busy,
      required this.onClear});
  @override
  Widget build(BuildContext context) {
    final rows = buffer.ranked;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('توصيات جلسة العرض الحالية (${rows.length})',
          style: Theme.of(context).textTheme.titleLarge),
      const Text(
          'هذه ذاكرة العرض المؤقتة فقط؛ افتح خطة المتابعة لاسترجاع اللقطات المحفوظة على الخادم. قد تتغير النتائج مع مرور الوقت.'),
      if (buffer.truncated)
        const Text(
            'بلغت القائمة حد 100 توصية. امسح القائمة بعد المراجعة للبدء بجمع نتائج جديدة.'),
      if (rows.isNotEmpty)
        OutlinedButton(
            onPressed: busy ? null : onClear,
            child: const Text('مسح قائمة العرض الحالية فقط')),
      for (final r in rows) AcademyRecommendationItem(row: r)
    ]);
  }
}
