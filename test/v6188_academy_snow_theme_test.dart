import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

void main() {
  test(
      'snow mode uses saved radius and white cards; legacy keeps approved programs colors',
      () {
    final parent = ThemeData.dark()
        .copyWith(extensions: const [InstitutionVisualTheme('snow', 28)]);
    final t = AcademyProgramVisualIdentity.theme(parent);
    expect(t.scaffoldBackgroundColor, const Color(0xFFF0F7FC));
    expect(t.cardTheme.color, Colors.white);
    expect((t.cardTheme.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(28));
    expect(AcademyProgramVisualIdentity.backgroundFor(parent).colors.last,
        const Color(0xFFE1EDF6));
    final legacy = ThemeData.light()
        .copyWith(extensions: const [InstitutionVisualTheme('legacy', 28)]);
    expect(AcademyProgramVisualIdentity.theme(legacy).scaffoldBackgroundColor,
        AcademyProgramVisualIdentity.ice);
    expect(AcademyProgramVisualIdentity.backgroundFor(legacy),
        AcademyProgramVisualIdentity.background);
  });
}
