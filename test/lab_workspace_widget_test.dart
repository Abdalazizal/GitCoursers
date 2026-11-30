import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/labs/code_solutions.dart';
import 'package:smart_horizons_academy/features/labs/lab_workspace_screen.dart';

import 'support/widget_hive.dart';

void main() {
  late Directory dir;
  WidgetHive.register();

  setUp(() {
    dir = WidgetHive.tempDir('labs_widget_');
  });

  Future<LocalStore> openStore(WidgetTester tester) async {
    // The workspace is a long form; the default 800x600 surface puts the
    // action buttons off-screen, so taps silently miss.
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'labs_${DateTime.now().microsecondsSinceEpoch}');
      return LocalStore.fromBox(box);
    }))!;
  }

  testWidgets('completing a training step is persisted', (tester) async {
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 2)));
    await tester.pumpAndSettle();

    expect(find.text('راجع هدف المختبر'), findsOneWidget);
    await tester.tap(find.text('راجع هدف المختبر'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    final saved = store.readRecords('labs_step_done_v1');
    expect(saved.single['id'], 'lab05_step1');
  });

  testWidgets('review tab shows the empty state with no submissions',
      (tester) async {
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 4)));
    await tester.pumpAndSettle();

    expect(
        find.textContaining('لا توجد حلول بانتظار المراجعة.'), findsOneWidget);
  });

  testWidgets('saving the editor draft writes a write-only draft record',
      (tester) async {
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'void main() {}');
    await tester.tap(find.text('حفظ المسودة'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    final drafts = store.readRecords('labs_drafts_v1');
    expect(drafts.single['text'], 'void main() {}');
    expect(drafts.single['revision'], 1);
  });

  testWidgets('challenges: search, hint reveal and self-check explanation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 3)));
    await tester.pumpAndSettle();

    expect(find.text('عدد النتائج: 3'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'ابحث في التحديات'), 'زوجي');
    await tester.pumpAndSettle();
    expect(find.text('عدد النتائج: 1'), findsOneWidget);

    await tester.tap(find.text('اكتب شرطاً يتحقق من عدد زوجي'));
    await tester.pumpAndSettle();
    expect(find.text('السيناريو: أعطِ الدالة عدداً صحيحاً وأرجِع هل هو زوجي.'),
        findsOneWidget);

    await tester.tap(find.text('أظهر التلميح 1 من 1'));
    await tester.pumpAndSettle();
    expect(find.text('تلميح 1: استخدم باقي القسمة على 2.'), findsOneWidget);

    await tester.tap(find.text('يعيد true للعدد 4'));
    await tester.pumpAndSettle();
    expect(
        find.text('تحقق 1 من 2. لم يُثبت بعد: يعيد false للعدد 7. '
            'الحل سيُرسل بحالته الحالية.'),
        findsOneWidget);
  });

  testWidgets('editor saves a named solution and lists it', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextField, 'المسودة'), 'void main() {}');
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'عنوان الحل'), 'حل تجريبي');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ كحل'));
    await tester.tap(find.text('حفظ كحل'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    final saved = store.readRecords('labs_solutions_v1');
    expect(saved.single['title'], 'حل تجريبي');
    expect(saved.single['text'], 'void main() {}');
    expect(find.text('الحلول المحفوظة (1):'), findsOneWidget);
  });

  testWidgets(
      'a revealed hint and ticked test are kept after reopening the lab',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اكتب شرطاً يتحقق من عدد زوجي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أظهر التلميح 1 من 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('يعيد true للعدد 4'));
    // Let the Hive write finish in real time before reading it back.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    final saved = store.readRecords('labs_challenge_progress_v1');
    expect(saved.single['challengeId'], 'lab05_ch2');
    expect(saved.single['revealed'], 1);
    expect(saved.single['checked'], [0]);
  });

  testWidgets('archived solutions can be viewed and restored from the editor',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    final active = CodeSolutions.create(
        id: 's1',
        title: 'حل نشط',
        language: 'dart',
        text: 'void main() {}',
        at: DateTime.utc(2026));
    final old = {
      ...CodeSolutions.create(
          id: 's2',
          title: 'حل مؤرشف',
          language: 'dart',
          text: 'void f() {}',
          at: DateTime.utc(2026)),
      'archived': true
    };
    await tester
        .runAsync(() => store.writeRecords(CodeSolutions.key, [active, old]));

    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
    await tester.pumpAndSettle();
    expect(find.text('حل نشط'), findsOneWidget);
    expect(find.text('حل مؤرشف'), findsNothing);

    await tester.tap(find.text('عرض المؤرشفة'));
    await tester.pumpAndSettle();
    expect(find.text('حل مؤرشف'), findsOneWidget);
    expect(find.text('حل نشط'), findsNothing);

    await tester.tap(find.byTooltip('استرجاع'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final rows = store.readRecords(CodeSolutions.key);
    expect(rows.firstWhere((r) => r['id'] == 's2')['archived'], false);
    expect(find.text('لا توجد حلول مؤرشفة.'), findsOneWidget);
  });

  testWidgets('an archived solution is deleted forever only after confirmation',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    final old = {
      ...CodeSolutions.create(
          id: 's2',
          title: 'حل مؤرشف',
          language: 'dart',
          text: 'void f() {}',
          at: DateTime.utc(2026)),
      'archived': true
    };
    await tester.runAsync(() => store.writeRecords(CodeSolutions.key, [old]));

    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض المؤرشفة'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(store.readRecords(CodeSolutions.key), hasLength(1));
    expect(store.readRecords(CodeSolutions.backupKey), isEmpty);

    await tester.tap(find.byTooltip('حذف نهائي'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'حذف نهائي'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(store.readRecords(CodeSolutions.key), isEmpty);
    final backed = store.readRecords(CodeSolutions.backupKey);
    expect(backed.single['id'], 's2');
    expect(backed.single['text'], 'void f() {}');
  });

  testWidgets('a backup is listed and restored as an active solution',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    final backup = {
      ...CodeSolutions.create(
          id: 's2',
          title: 'حل من النسخة',
          language: 'dart',
          text: 'void f() {}',
          at: DateTime.utc(2026)),
      'archived': true,
      'backedUpAt': '2026-11-16T09:00:00.000Z'
    };
    await tester
        .runAsync(() => store.writeRecords(CodeSolutions.backupKey, [backup]));

    await tester.pumpWidget(
        MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('النسخ الاحتياطية'));
    await tester.pumpAndSettle();
    expect(find.text('حل من النسخة'), findsOneWidget);

    await tester.tap(find.byTooltip('استعادة'));
    await settleStorage(tester); // two sequential writes, then setState
    expect(store.readRecords(CodeSolutions.backupKey), isEmpty);
    final restored =
        store.readRecords(CodeSolutions.key).firstWhere((r) => r['id'] == 's2');
    expect(restored['archived'], false);
    expect(find.text('لا توجد نسخ احتياطية.'), findsOneWidget);
  });
}
