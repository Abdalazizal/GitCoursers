import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_snow_scope.dart';

void main() {
  testWidgets(
      'snow scope selects palette and radius while legacy preserves parent',
      (tester) async {
    ThemeData? observed;
    Future<void> pump(String mode) async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark()
              .copyWith(extensions: [InstitutionVisualTheme(mode, 27)]),
          home: AcademySnowScope(builder: (context) {
            observed = Theme.of(context);
            return const Scaffold(body: Text('اختبار'));
          })));
      // MaterialApp animates between themes; read the settled theme.
      await tester.pumpAndSettle();
    }

    await pump('snow');
    expect(observed!.colorScheme.primary, const Color(0xFF345B75));
    expect(
        (observed!.inputDecorationTheme.enabledBorder as OutlineInputBorder)
            .borderRadius,
        BorderRadius.circular(27));
    await pump('legacy');
    expect(observed!.brightness, Brightness.dark);
    await pump('application');
    expect(observed!.brightness, Brightness.dark);
  });
}
