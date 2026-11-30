import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import '../../../core/academy/academy_saved_recommendation_item.dart';

class AcademySavedRecommendationCard extends StatelessWidget {
  final AcademySavedRecommendationItem item;
  final bool busy;
  final ValueChanged<String> onState;
  const AcademySavedRecommendationCard(
      {super.key,
      required this.item,
      required this.busy,
      required this.onState});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.title, style: Theme.of(context).textTheme.titleMedium),
            Text(item.courseTitle),
            Text(
                'أنشطة متبقية وقت الرصد: ${item.remaining} | واجبات معادة: ${item.returned}'),
            Text(
                'رصد: ${DateTime.fromMillisecondsSinceEpoch(item.observedAtMs).toLocal()}'),
            AcademyDropdown<String>(
                value: item.state,
                isExpanded: true,
                items: [
                  for (final s in AcademySavedRecommendationItem.states)
                    DropdownMenuItem(
                        value: s,
                        child: Text(AcademySavedRecommendationItem.label(s)))
                ],
                onChanged: busy
                    ? null
                    : (v) {
                        if (v != null) onState(v);
                      })
          ])));
}
