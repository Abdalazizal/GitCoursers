import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_customization_studio.dart';
import 'support/studio_tabs.dart';

void main() {
  test('extended tooltip seconds are persisted and validated', () {
    for (final seconds in [1, 2, 3, 5, 7, 10]) {
      final original = StudentVisualSettings(tooltipSeconds: seconds);
      expect(StudentVisualSettings.decode(original.encode()).tooltipSeconds,
          seconds);
    }
    expect(
        StudentVisualSettings.decode('{"tooltipSeconds":999}').tooltipSeconds,
        3);
  });

  testWidgets('studio exposes active refresh and live preview controls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1650, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var reads = 0;
    await tester.pumpWidget(MaterialApp(
        home: StudentCustomizationStudio(
      initialLayout: DashboardLayout.defaults(),
      initialVisual: const StudentVisualSettings(),
      onRefresh: () async {
        reads += 1;
      },
    )));
    expect(find.text('استوديو تخصيص لوحة الطالب'), findsOneWidget);
    await tester.tap(find.text('تحديث بيانات لوحة الطالب'));
    await tester.pump();
    expect(reads, 1);
    expect(find.textContaining('تم تحديث بيانات لوحة الطالب'), findsOneWidget);
    await openStudioTab(tester, 'المظهر والتخطيط');
    expect(find.byKey(const ValueKey('tooltip_10')), findsOneWidget);
    expect(find.byKey(const ValueKey('tooltip_7')), findsOneWidget);
  });
}
