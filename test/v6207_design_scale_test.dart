import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_design_metrics.dart';

Future<BorderRadius> scaledIn(
    WidgetTester tester, double corner, double design) async {
  late BorderRadius result;
  await tester.pumpWidget(MaterialApp(
      // No theme animation: read the new theme at once.
      themeAnimationDuration: Duration.zero,
      theme: ThemeData(
          cardTheme: CardThemeData(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(corner)))),
      home: Builder(builder: (context) {
        result = AcademyDesignMetrics.scaled(context, design);
        return const SizedBox();
      })));
  return result;
}

void main() {
  testWidgets('at the default corner setting a design radius is unchanged',
      (tester) async {
    expect(await scaledIn(tester, 18, 12), BorderRadius.circular(12));
    expect(await scaledIn(tester, 18, 22), BorderRadius.circular(22));
  });

  testWidgets('sharper or rounder settings keep the proportions',
      (tester) async {
    expect(await scaledIn(tester, 9, 12), BorderRadius.circular(6));
    expect(await scaledIn(tester, 27, 12), BorderRadius.circular(18));
    expect(await scaledIn(tester, 0, 22), BorderRadius.zero);
  });
}
