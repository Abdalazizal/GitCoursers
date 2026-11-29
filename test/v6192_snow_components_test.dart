import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

void main() {
  test(
      'snow scope updates dialogs, sheets, pickers and navigation after dark parent',
      () {
    const o = InstitutionVisualOptions(palette: 'iris', radius: 24);
    final parent = ThemeData.dark().copyWith(
        extensions: const [InstitutionVisualTheme('snow', 18, options: o)]);
    final t = AcademyProgramVisualIdentity.theme(parent);
    expect(t.dialogTheme.backgroundColor, Colors.white);
    expect(t.popupMenuTheme.color, Colors.white);
    expect(t.bottomSheetTheme.backgroundColor, Colors.white);
    expect(t.datePickerTheme.headerBackgroundColor, o.primary);
    expect(t.navigationBarTheme.indicatorColor, o.gradientEnd);
    expect((t.dialogTheme.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(24));
  });
  testWidgets(
      'institution scope applies chosen palette to controls without changing application mode',
      (tester) async {
    const o = InstitutionVisualOptions(palette: 'jade', radius: 22);
    final parent = ThemeData.dark().copyWith(
        extensions: const [InstitutionVisualTheme('snow', 18, options: o)]);
    await tester.pumpWidget(MaterialApp(
        theme: parent,
        home: Builder(builder: (context) {
          final t = InstitutionVisualTheme.resolve(context, legacySnow: false);
          expect(t.dialogTheme.backgroundColor, Colors.white);
          expect(t.datePickerTheme.headerBackgroundColor, o.primary);
          expect(t.snackBarTheme.backgroundColor, o.ink);
          return const SizedBox();
        })));
  });
}
