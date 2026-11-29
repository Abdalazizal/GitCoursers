import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_customization_studio.dart';
import 'support/studio_tabs.dart';

void main() {
  test('new visual settings survive local encode/decode', () {
    const prefs = StudentVisualSettings(
        tooltipSeconds: 5, motionLevel: 'off', performanceMode: true);
    final next = StudentVisualSettings.decode(prefs.encode());
    expect(next.tooltipSeconds, 5);
    expect(next.motionLevel, 'off');
    expect(next.performanceMode, isTrue);
    expect(
        StudentVisualSettings.decode(
                '{"tooltipSeconds":99,"motionLevel":"invalid"}')
            .tooltipSeconds,
        3);
    expect(
        StudentVisualSettings.decode(
                '{"tooltipSeconds":99,"motionLevel":"invalid"}')
            .motionLevel,
        'subtle');
    expect(StudentVisualSettings.decode(null).performanceMode, isFalse);
  });

  testWidgets('studio exposes performance and tooltip controls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1560, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: StudentCustomizationStudio(
            initialLayout: DashboardLayout.defaults(),
            initialVisual: const StudentVisualSettings())));
    // The section list (ReorderableListView) lives on the sections tab.
    expect(find.byType(ReorderableListView), findsOneWidget);
    await openStudioTab(tester, 'المظهر والتخطيط');
    expect(find.text('الحركة وسرعة الاستجابة'), findsOneWidget);
    expect(find.text('وضع الأداء الخفيف'), findsOneWidget);
    expect(find.text('مدة ظهور التلميحات'), findsOneWidget);
    expect(find.text('3 ث'), findsOneWidget);
  });

  testWidgets('cancelling a changed studio does not return saved preferences',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1560, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    StudentCustomizationResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await Navigator.of(context)
                      .push<StudentCustomizationResult>(
                    MaterialPageRoute(
                      builder: (_) => StudentCustomizationStudio(
                        initialLayout: DashboardLayout.defaults(),
                        initialVisual: const StudentVisualSettings(),
                      ),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('وضع الدراسة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء التخصيص'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء التخصيص؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء التغييرات'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
