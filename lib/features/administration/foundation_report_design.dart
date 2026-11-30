import '../../app/institution_visual_theme.dart';
import 'package:flutter/material.dart';

/// A scoped light theme for the reporting suite. Does not change the application's
/// saved global theme or other administration screens.
class FoundationReportDesign {
  static const snow = Color(0xfff0f7fc),
      ink = Color(0xff173a56),
      accent = Color(0xff345b75);
  static ThemeData theme(BuildContext context) {
    final base = Theme.of(context);
    if (base.extension<InstitutionVisualTheme>()?.mode != null &&
        base.extension<InstitutionVisualTheme>()?.mode != 'legacy') {
      return InstitutionVisualTheme.resolve(context, legacySnow: true);
    }
    // V6.207 unification: administration screens follow the app's own
    // theme (the user's colours, light or dark mode, radii and fonts) instead
    // of a separate fixed palette. The constants above stay for callers.
    return base;
  }
}
