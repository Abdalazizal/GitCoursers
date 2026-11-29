import 'package:flutter/material.dart';
import '../../../core/academy/academy_saved_recommendation_item.dart';
import '../../../core/academy/academy_saved_recommendation_snapshot.dart';

class AcademySavedRecommendationFilter extends StatelessWidget {
  final AcademySavedRecommendationSnapshot snapshot;
  final String value;
  final ValueChanged<String>? onChanged;
  const AcademySavedRecommendationFilter(
      {super.key,
      required this.snapshot,
      required this.value,
      required this.onChanged});
  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 4, children: [
        ChoiceChip(
            label: Text('الكل (${snapshot.items.length})'),
            selected: value == 'all',
            onSelected: onChanged == null ? null : (_) => onChanged!('all')),
        for (final s in AcademySavedRecommendationItem.states)
          ChoiceChip(
              label: Text(
                  '${AcademySavedRecommendationItem.label(s)} (${snapshot.counts[s]})'),
              selected: value == s,
              onSelected: onChanged == null ? null : (_) => onChanged!(s))
      ]);
}
