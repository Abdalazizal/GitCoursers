import 'package:flutter/material.dart';
import '../../../app/institution_visual_theme.dart';
import 'academy_program_visual_identity.dart';

/// Opt-in theme scope for screens that previously used the global application
/// theme. Legacy and application modes are deliberately unchanged.
class AcademySnowScope extends StatelessWidget {
  const AcademySnowScope({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  Widget build(BuildContext context) {
    final parent = Theme.of(context);
    if (parent.extension<InstitutionVisualTheme>()?.mode != 'snow') {
      return Builder(builder: builder);
    }
    return Theme(
        data: AcademyProgramVisualIdentity.theme(parent),
        child: Builder(builder: builder));
  }
}
