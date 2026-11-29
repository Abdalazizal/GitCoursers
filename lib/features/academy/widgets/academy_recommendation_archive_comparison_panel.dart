import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_archive_comparison.dart';

class AcademyRecommendationArchiveComparisonPanel extends StatelessWidget {
  final AcademyRecommendationArchiveComparison value;
  const AcademyRecommendationArchiveComparisonPanel(
      {super.key, required this.value});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مقارنة الرصد', style: Theme.of(context).textTheme.titleLarge),
            Text(
                'سياقات مشتركة: ${value.matched} | تغيّر العدادات: ${value.changed}'),
            Text(
                'في السابقة فقط: ${value.onlyBefore} | في اللاحقة فقط: ${value.onlyAfter}'),
            Text('فرق الأنشطة المتبقية في المشتركة: ${value.remainingDelta}'),
            Text('فرق الواجبات المعادة في المشتركة: ${value.returnedDelta}'),
            Text(
                'مرات الإغفال: ${value.beforeOmitted} ← ${value.afterOmitted}'),
            const Text(
                'غياب توصية لا يعني إنجاز النشاط. قد تختلف التغطية والصلاحيات والسعة؛ ليست هذه مقارنة للدرجات.')
          ])));
}
