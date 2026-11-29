import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/labs/institution_lab_screen.dart';

/// Phase 2 audit: opened from the Labs toolbar in local mode, this screen
/// created a Firebase client eagerly and failed to build (grey error box).
void main() {
  testWidgets('institution labs open without Firebase and explain why',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: InstitutionLabScreen()));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('تتطلب خدمة الحسابات'), findsOneWidget);
    final design = tester.widget<ButtonStyleButton>(find.ancestor(
        of: find.text('تصميم مختبر (للمعلم المخول)'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(design.onPressed, isNull);
  });
}
