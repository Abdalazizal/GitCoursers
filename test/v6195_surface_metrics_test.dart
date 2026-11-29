import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/app/institution_surface_metrics.dart';
import 'package:smart_horizons_academy/app/horizon_theme_extension.dart';

void main() {
  const o =
      InstitutionVisualOptions(palette: 'jade', spacing: 'relaxed', radius: 26);
  testWidgets('resolved snow scope uses configured size and palette',
      (tester) async {
    final parent = ThemeData.dark().copyWith(
        extensions: const [InstitutionVisualTheme('snow', 18, options: o)]);
    final t = InstitutionVisualTheme.resolveFrom(parent, legacySnow: false);
    expect(t.colorScheme.primary, o.primary);
    expect(t.extension<HorizonThemeExtension>()!.heroStart, o.primary);
    expect(t.inputDecorationTheme.focusedBorder, isA<OutlineInputBorder>());
    await tester.pumpWidget(MaterialApp(
        theme: t,
        home: Builder(builder: (context) {
          final m = InstitutionSurfaceMetrics.of(context);
          expect(m.radius, 26);
          expect(m.padding, o.verticalPadding);
          expect(m.snow, true);
          return const SizedBox();
        })));
  });
  testWidgets('unresolved application theme keeps legacy metrics',
      (tester) async {
    final parent = ThemeData.dark().copyWith(
        extensions: const [InstitutionVisualTheme('snow', 18, options: o)]);
    await tester.pumpWidget(MaterialApp(
        theme: parent,
        home: Builder(builder: (context) {
          expect(InstitutionSurfaceMetrics.of(context).snow, false);
          return const SizedBox();
        })));
  });
}
