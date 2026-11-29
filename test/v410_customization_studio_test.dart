import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_customization_studio.dart';
import 'support/studio_tabs.dart';

void main() {
  testWidgets('customization studio shows save and cancel actions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: StudentCustomizationStudio(
            initialLayout: DashboardLayout.defaults(),
            initialVisual: const StudentVisualSettings())));
    expect(find.text('إدارة الأقسام وترتيبها'), findsOneWidget);
    expect(find.text('حفظ التخصيص'), findsOneWidget);
    expect(find.text('إلغاء التخصيص'), findsOneWidget);
    await openStudioTab(tester, 'معاينة اللوحة');
    expect(find.text('معاينة فورية للوحة'), findsOneWidget);
  });

  testWidgets('studio offers layout and color choices', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: StudentCustomizationStudio(
            initialLayout: DashboardLayout.defaults(),
            initialVisual: const StudentVisualSettings())));
    expect(find.text('إدارة الأقسام وترتيبها'), findsOneWidget);
    await openStudioTab(tester, 'المظهر والتخطيط');
    expect(find.text('كثافة التخطيط'), findsOneWidget);
    expect(find.text('الرسوم البيانية واتجاهات التعلم'), findsOneWidget);
    expect(find.text('استعادة الافتراضي'), findsOneWidget);
  });
}
