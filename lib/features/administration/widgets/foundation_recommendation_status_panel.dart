import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_admin_status.dart';

class FoundationRecommendationStatusPanel extends StatelessWidget {
  final AcademyRecommendationAdminStatus status;
  const FoundationRecommendationStatusPanel({super.key, required this.status});
  static const labels = {
    'saved': 'لقطات مسجلة',
    'expired': 'لقطات منتهية',
    'automatic': 'ضوابط آلية مفعلة',
    'scanning': 'جولات بحالة مسح',
    'complete': 'جولات منتهية',
    'scanned': 'المفحوصة',
    'advanced': 'المتقدمة',
    'finished': 'المنتهية',
    'ineligible': 'غير المؤهلة',
    'policy_paused': 'السياسة متوقفة',
    'stale': 'جولة غير سارية',
    'failed': 'فشل',
    'skipped': 'تجاوز',
    'invalid': 'سجلات غير سليمة'
  };
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('عدادات المؤسسة المسجلة (ليست لقطة ذرية)',
            style: Theme.of(context).textTheme.titleMedium),
        for (final e in status.counts.entries)
          ListTile(
              title: Text(labels[e.key] ?? e.key),
              trailing: Text(e.value?.toString() ?? 'غير متاح')),
        Text(
            'آخر دورة للعامل على مستوى المنصة: ${status.lastTickMs == null ? 'لم تسجل' : DateTime.fromMillisecondsSinceEpoch(status.lastTickMs!).toLocal()}'),
        for (final e in status.stats.entries)
          ListTile(
              title: Text(labels[e.key] ?? e.key), trailing: Text('${e.value}'))
      ]);
}
