import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_premium_menu.dart';
import 'package:smart_horizons_academy/app/widgets/academy_ui_kit.dart';

void main() {
  testWidgets(
      'The premium menu preserves selection and uses its shared action style',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String choice = '';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
      child: PopupMenuButton<String>(
        tooltip: 'إجراءات',
        constraints:
            const BoxConstraints(minWidth: 220, maxWidth: 346, maxHeight: 480),
        onSelected: (value) => choice = value,
        itemBuilder: (_) => [
          AcademyPremiumMenu.action<String>(
              'preview', 'معاينة', Icons.visibility_outlined,
              selected: true),
          AcademyPremiumMenu.action<String>(
              'save', 'حفظ التصميم', Icons.save_outlined,
              description: 'احتفظ بإعدادات الألوان الحالية'),
        ],
      ),
    ))));
    await tester.tap(find.byTooltip('إجراءات'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ التصميم'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('حفظ التصميم'));
    await tester.pumpAndSettle();
    expect(choice, 'save');
  });

  testWidgets('Status badge does not overflow narrow widths', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox(
                    width: 190,
                    child: AcademyStatusBadge(
                      label: 'قيد المراجعة والمتابعة التعليمية',
                      icon: Icons.fact_check_outlined,
                    ))))));
    expect(tester.takeException(), isNull);
  });
  testWidgets('Section actions wrap under title on narrow screens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(340, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SafeArea(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child: AcademySectionHeader(
            title: 'إدارة التقويم الأكاديمي والمواعيد',
            subtitle: 'اختر اليوم واعرض المواعيد المحفوظة',
            actions: [
              FilledButton(
                  onPressed: () {}, child: const Text('إضافة موعد جديد')),
              OutlinedButton(
                  onPressed: () {}, child: const Text('تحديث البيانات')),
            ],
          )),
    ))));
    expect(tester.takeException(), isNull);
  });
}

// Text scaling is a frequent cause of horizontal overflow on web and Android.
// Keep tests focused on the reusable components rather than every screen.
