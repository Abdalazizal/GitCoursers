import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_archive_status.dart';

class FoundationRecommendationArchiveStatusPanel extends StatelessWidget {
  final AcademyRecommendationArchiveStatus status;
  const FoundationRecommendationArchiveStatusPanel(
      {super.key, required this.status});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مؤشرات أرشيف الجولات',
                style: Theme.of(context).textTheme.titleMedium),
            for (final e in {
              'السجلات المخزنة': status.stored,
              'المنتهية': status.expired,
              'غير المنتهية': status.unexpired
            }.entries)
              ListTile(
                  dense: true,
                  title: Text(e.key),
                  trailing: Text(e.value?.toString() ?? 'غير متاح')),
            if (status.inconsistent != false)
              const Text('العدادات متعذرة أو غير متطابقة؛ الاستعلامات مستقلة.'),
            const Text('لا تعرض الإدارة محتوى توصيات الطلاب.')
          ])));
}
