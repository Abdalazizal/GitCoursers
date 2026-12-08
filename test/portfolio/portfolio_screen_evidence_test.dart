// The portfolio screen shows automated acceptance evidence apart from the
// manual review records, per batch and per system, and never writes either.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/enterprise/requirement_tracker.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/enterprise/enterprise_portfolio_screen.dart';

import '../support/widget_hive.dart';

void main() {
  late Directory dir;
  WidgetHive.register();
  setUp(() => dir = WidgetHive.tempDir('portfolio_evidence_'));

  testWidgets(
      'automated evidence is counted per batch, opens per system, and leaves the manual review untouched',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>(
          'portfolio_${DateTime.now().microsecondsSinceEpoch}'));
    }))!;
    await tester.pumpWidget(MaterialApp(
        home: EnterprisePortfolioScreen(
            store: store, canManage: false, onOpenModule: (_, __) async {})));
    // The screen reads two bundled assets before it leaves its spinner;
    // wait for that, not for a fixed time.
    await settleStorageUntil(tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty);

    expect(find.text('أدلة قبول آلية 50'), findsOneWidget);
    expect(find.text('القبول البشري (توثيق يدوي): 0 / 30.'), findsOneWidget);
    expect(find.textContaining('أدلة قبول آلية مسجلة لـ 30 من 30 نظاماً'),
        findsOneWidget);

    await tester.tap(find.text('الدفعة 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أدلة قبول آلية مسجلة لـ 20 من 30 نظاماً'),
        findsOneWidget);
    await tester.tap(find.text('بأدلة قبول آلية'));
    await tester.pumpAndSettle();
    expect(find.text('20 نتيجة مطابقة'), findsOneWidget);

    await tester.tap(find.text('الدفعة 3'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد أدلة قبول آلية مسجلة لأنظمة هذه الدفعة.'),
        findsOneWidget);
    expect(find.text('0 نتيجة مطابقة'), findsOneWidget);

    await tester.tap(find.text('الدفعة 1'));
    await tester.pumpAndSettle();
    expect(find.text('30 نتيجة مطابقة'), findsOneWidget);
    await tester.tap(find.byTooltip('أدلة القبول الآلية').first);
    await tester.pumpAndSettle();
    expect(find.text('أدلة القبول الآلية · لوحة الطالب'), findsOneWidget);
    expect(find.text('لوحة شخصية تتحدث بعد تعديل أي مهمة دون إعادة تشغيل'),
        findsOneWidget);
    expect(find.text('الاختبارات (4)'), findsOneWidget);
    expect(find.text('نسخ أوامر التشغيل'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    expect(store.read(RequirementTracker.key), isNull);
  });
}
