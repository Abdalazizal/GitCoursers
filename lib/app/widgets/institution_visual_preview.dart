import 'package:flutter/material.dart';
import '../institution_visual_profile.dart';
import 'institution_visual_control_preview.dart';

/// Shared preview follows the selected draft; never modifies the live theme.
class InstitutionVisualPreview extends StatelessWidget {
  const InstitutionVisualPreview(
      {super.key, required this.profile, required this.globalRadius});
  final InstitutionVisualProfile profile;
  final double globalRadius;
  @override
  Widget build(BuildContext context) {
    final o = profile.options;
    if (profile.mode != 'snow') {
      return Card(
          child: ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: Text(profile.mode == 'legacy'
                  ? 'الهوية السابقة'
                  : 'وراثة مظهر التطبيق'),
              subtitle: const Text(
                  'تُحفظ الخيارات الثلجية دون تفعيلها في هذا النمط.')));
    }
    return InstitutionVisualControlPreview(
        options: o, globalRadius: globalRadius);
  }
}
