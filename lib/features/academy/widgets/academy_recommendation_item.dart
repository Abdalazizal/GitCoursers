import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';

class AcademyRecommendationItem extends StatelessWidget {
  const AcademyRecommendationItem({super.key, required this.row});
  final Map<String, dynamic> row;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row['courseTitle'] as String,
                style: Theme.of(context).textTheme.labelLarge),
            Text(row['title'] as String,
                style: Theme.of(context).textTheme.titleMedium),
            HorizonFlow(spacing: 8, children: [
              if ((row['returned'] as int) > 0)
                HorizonInfoChip(
                    avatar: const Icon(Icons.rate_review_outlined),
                    label: Text('للمراجعة: ${row['returned']}')),
              if ((row['remaining'] as int) > 0)
                HorizonInfoChip(
                    avatar: const Icon(Icons.pending_actions),
                    label: Text('لم تشارك فيها: ${row['remaining']}'))
            ]),
            SelectableText('الدرس: ${row['lessonId']}')
          ])));
}
