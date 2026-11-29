import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

void main() {
  testWidgets(
      'snow palette replaces legacy accent, stroke and background without changing status colors',
      (tester) async {
    const options = InstitutionVisualOptions(palette: 'jade');
    final parent = ThemeData.dark().copyWith(extensions: const [
      InstitutionVisualTheme('snow', 20, options: options)
    ]);
    final t = AcademyProgramVisualIdentity.theme(parent);
    expect(t.colorScheme.brightness, Brightness.light);
    expect(t.colorScheme.surfaceContainerHighest, options.gradientEnd);
    await tester.pumpWidget(MaterialApp(
        theme: parent,
        home: Builder(builder: (context) {
          expect(
              AcademyProgramVisualIdentity.token(
                  context, AcademyProgramVisualIdentity.royalBlue),
              options.secondary);
          expect(
              AcademyProgramVisualIdentity.token(
                  context, AcademyProgramVisualIdentity.stroke),
              options.stroke);
          expect(
              AcademyProgramVisualIdentity.token(
                  context, AcademyProgramVisualIdentity.red),
              AcademyProgramVisualIdentity.red);
          return const SizedBox();
        })));
  });
}
