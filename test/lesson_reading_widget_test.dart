import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/features/academy/lesson_reading_screen.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'reader stores a sourced note and checkpoint without awarding progress; withdrawal hides content',
      (tester) async {
    // Tall surface: the reader's actions sit below the default 800x600 view.
    await tester.binding.setSurfaceSize(const Size(900, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = Directory.systemTemp.createTempSync('academy_reader_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => dir.path);
    final store = (await tester.runAsync(LocalStore.open))!;
    final nodes = <Map<String, dynamic>>[];
    String? parent;
    for (final type in AcademyCurriculum.types.take(8)) {
      final n = AcademyCurriculum.create(
          id: type,
          type: type,
          title: type,
          parentId: parent,
          body: 'المصدر الأول\n\nالمصدر الثاني',
          outcome: 'هدف موثق');
      n['status'] = 'published';
      nodes.add(n);
      parent = type;
    }
    await tester
        .runAsync(() => store.writeRecords(AcademyCurriculum.nodesKey, nodes));
    await tester.pumpWidget(MaterialApp(
        home: LessonReadingScreen(store: store, lessonId: 'lesson')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التالية'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ موضع التوقف'));
    // Real I/O time for the Hive write; bounded frames (the reader always
    // shows a progress bar, so it never "settles").
    await settleStorage(tester, rounds: 12, settle: false);
    expect(store.readRecords(LessonReading.key).single['paragraph'], 1);
    await tester.tap(find.text('ملاحظة على الفقرة'));
    await settleStorage(tester, rounds: 4, settle: false);
    await tester.enterText(find.byType(TextField), 'ملاحظتي المرتبطة');
    await tester.tap(find.text('حفظ الملاحظة'));
    await settleStorage(tester, rounds: 12, settle: false);
    final saved = store.readRecords(LessonReading.key).single;
    expect((saved['notes'] as List).single['quote'], 'المصدر الثاني');
    expect(store.readRecords(LessonProgress.key), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MaterialApp(
        home: LessonReadingScreen(store: store, lessonId: 'lesson')));
    await tester.pumpAndSettle();
    expect(find.text('الفقرة 2 من 2'), findsOneWidget);
    await tester.tap(find.text('ملاحظة على الفقرة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'مسودة عند تغير المصدر');
    nodes[7]['status'] = 'approved';
    await tester
        .runAsync(() => store.writeRecords(AcademyCurriculum.nodesKey, nodes));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ الملاحظة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مسودة عند تغير المصدر'), findsOneWidget);
    expect(
        find.text(
            'تغير المنهج أو الملاحظات في شاشة أخرى. حدّث البيانات قبل التحرير حتى لا تُفقد تعديلاتك.'),
        findsOneWidget);
    expect(find.text('المصدر الثاني'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await closeHiveInWidgetTest(tester, settle: false);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), null);
    dir.deleteSync(recursive: true);
  });
}
