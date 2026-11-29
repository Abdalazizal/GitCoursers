import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

void main() {
  test('settings round trip and invalid settings use defaults', () {
    const o = InstitutionVisualOptions(
        palette: 'jade', spacing: 'relaxed', radius: 24);
    final r = InstitutionVisualOptions.read(o.encode());
    expect(r.palette, 'jade');
    expect(r.spacing, 'relaxed');
    expect(r.radius, 24);
    expect(InstitutionVisualOptions.read('{bad').palette, 'ice');
    expect(() => const InstitutionVisualOptions(radius: 31).encode(),
        throwsFormatException);
  });
  test('snow palette controls gradients and radius without changing legacy',
      () {
    const o = InstitutionVisualOptions(
        palette: 'iris', spacing: 'compact', radius: 9);
    final base = ThemeData.light();
    final snow = base.copyWith(
        extensions: const [InstitutionVisualTheme('snow', 25, options: o)]);
    final t = AcademyProgramVisualIdentity.theme(snow);
    expect(t.colorScheme.primary, o.primary);
    expect(t.scaffoldBackgroundColor, o.background);
    expect((t.cardTheme.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(9));
    expect(AcademyProgramVisualIdentity.navigationFor(snow).colors.last,
        o.secondary);
    expect(
        AcademyProgramVisualIdentity.theme(base.copyWith(extensions: const [
          InstitutionVisualTheme('legacy', 25, options: o)
        ])).colorScheme.primary,
        AcademyProgramVisualIdentity.deepNavy);
  });
  testWidgets('institution admin theme applies controls in snow mode only',
      (tester) async {
    const o = InstitutionVisualOptions(
        palette: 'jade', spacing: 'relaxed', radius: 29);
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark().copyWith(
            extensions: const [InstitutionVisualTheme('snow', 12, options: o)]),
        home: Builder(builder: (ctx) {
          final theme = InstitutionVisualTheme.resolve(ctx, legacySnow: false);
          expect(theme.colorScheme.primary, o.primary);
          expect(
              theme.cardTheme.margin, const EdgeInsets.symmetric(vertical: 10));
          expect((theme.cardTheme.shape as RoundedRectangleBorder).borderRadius,
              BorderRadius.circular(29));
          return const SizedBox();
        })));
  });
}
