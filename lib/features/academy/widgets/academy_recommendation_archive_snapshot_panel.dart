import 'package:flutter/material.dart';
import '../../../core/academy/academy_saved_recommendation_snapshot.dart';
import '../../../core/academy/academy_saved_recommendation_item.dart';

class AcademyRecommendationArchiveSnapshotPanel extends StatelessWidget {
  final AcademySavedRecommendationSnapshot snapshot;
  const AcademyRecommendationArchiveSnapshotPanel(
      {super.key, required this.snapshot});
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('لقطة تاريخية للعرض فقط (${snapshot.items.length})',
            style: Theme.of(context).textTheme.titleLarge),
        for (final i in snapshot.items)
          Card(
              child: ListTile(
                  title: Text(i.title),
                  subtitle: Text(
                      '${i.courseTitle}\n${AcademySavedRecommendationItem.label(i.state)} | متبقٍ ${i.remaining} | معاد ${i.returned}')))
      ]);
}
