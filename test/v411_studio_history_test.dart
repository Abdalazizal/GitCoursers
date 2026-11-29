import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_customization_studio.dart';

void main() {
  testWidgets('studio renders section drag handles and undo/redo controls',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1560, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: StudentCustomizationStudio(
        initialLayout: DashboardLayout.defaults(),
        initialVisual: const StudentVisualSettings(),
      ),
    )));
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(find.byType(ReorderableDragStartListener), findsWidgets);
    expect(find.byKey(const ValueKey('section_summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('section_recent')), findsOneWidget);
    expect(find.byTooltip('تراجع عن آخر تغيير'), findsOneWidget);
    expect(find.byTooltip('إعادة التغيير'), findsOneWidget);
  });

  test('layout order is preserved when normalized before persistence', () {
    final initial = DashboardLayout.defaults();
    final next = DashboardLayout.move(initial, 'summary', 1);
    final decoded = DashboardLayout.decode(DashboardLayout.encode(next));
    expect(decoded.first['id'], 'next');
    expect(decoded[1]['id'], 'summary');
    expect(initial.first['id'], 'summary');
  });
}
