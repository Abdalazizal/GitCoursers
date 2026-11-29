import 'package:flutter/material.dart';
import '../../core/learning/progress_tracking.dart';
import '../../app/widgets/academy_select_field.dart';

/// Chooses the track an assessment counts toward. Empty value means no track.
class TrackPicker extends StatelessWidget {
  const TrackPicker(
      {super.key,
      required this.nodes,
      required this.value,
      required this.onChanged});

  final List<Map<String, dynamic>> nodes;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = ProgressTracking.trackOptions(nodes);
    final selected = options.any((o) => o['id'] == value) ? value : '';
    return AcademySelectField<String>(
      label: 'المسار المرتبط بهذا التقييم',
      icon: Icons.route_rounded,
      helperText:
          'يؤثر في نسبة المسار: 20% من متوسط تقييماته. بدون مسار لا يدخل في النسبة.',
      helperMaxLines: 3,
      value: selected,
      options: <String, String>{
        '': 'بلا مسار',
        for (final o in options) o['id']!: o['title']!,
      },
      onChanged: (v) => onChanged(v ?? ''),
    );
  }
}
