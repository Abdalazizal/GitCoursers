import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';

void main() {
  testWidgets('snow unifies administration, application mode respects parent',
      (tester) async {
    for (final mode in ['snow', 'application', 'legacy']) {
      await tester.pumpWidget(MaterialApp(
          // Expectations run during build: compare settled themes, not an
          // interpolation between the previous and the next mode.
          themeAnimationDuration: Duration.zero,
          theme: ThemeData.dark()
              .copyWith(extensions: [InstitutionVisualTheme(mode, 20)]),
          home: Builder(builder: (context) {
            final admin =
                    InstitutionVisualTheme.resolve(context, legacySnow: false),
                report =
                    InstitutionVisualTheme.resolve(context, legacySnow: true);
            if (mode == 'snow') {
              expect(admin.brightness, Brightness.light);
              expect(report.scaffoldBackgroundColor,
                  admin.scaffoldBackgroundColor);
            }
            if (mode == 'application') {
              expect(admin, Theme.of(context));
              expect(report, Theme.of(context));
            }
            if (mode == 'legacy') {
              expect(admin.brightness, Brightness.dark);
              expect(report.brightness, Brightness.light);
            }
            return const SizedBox();
          })));
    }
  });
}
