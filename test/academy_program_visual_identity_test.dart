import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/horizon_theme_extension.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

void main() {
  test('approved ice-blue identity is scoped and does not mutate the parent',
      () {
    final parent = ThemeData.dark();
    final themed = AcademyProgramVisualIdentity.theme(parent);
    expect(parent.brightness, Brightness.dark);
    expect(themed.brightness, Brightness.light);
    expect(themed.colorScheme.primary, AcademyProgramVisualIdentity.deepNavy);
    expect(themed.scaffoldBackgroundColor, AcademyProgramVisualIdentity.ice);
    expect(themed.extension<HorizonThemeExtension>()!.accent,
        AcademyProgramVisualIdentity.brightCyan);
    expect(parent.extension<HorizonThemeExtension>(), isNull);
  });

  testWidgets('metric tile displays its real number and Arabic label',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AcademyProgramVisualIdentity.theme(ThemeData.light()),
      home: const Scaffold(
          body: Center(
              child: SizedBox(
                  width: 220,
                  child: AcademyProgramMetricTile(
                    label: 'برامج منشورة',
                    value: '12',
                    icon: Icons.school_outlined,
                    accent: AcademyProgramVisualIdentity.royalBlue,
                  )))),
    ));
    expect(find.text('برامج منشورة'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
  });
}
