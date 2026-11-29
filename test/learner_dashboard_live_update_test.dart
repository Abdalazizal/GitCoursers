import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/learner_dashboard_screen.dart';
import 'support/widget_hive.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_dashboard_premium.dart';

/// Section 01 item 01: the learner dashboard must refresh its counts after a
/// stored task changes, without the screen being reopened.
/// The task counter as shown in the summary metric strip (other cards may
/// show the same fraction).
Finder inSummary(String value) => find.descendant(
    of: find.byType(StudentMetricStrip), matching: find.text(value));

void main() {
  late Directory dir;

  setUp(() {
    dir = WidgetHive.tempDir('dashboard_live_');
  });

  WidgetHive.register(); // closes Hive outside the fake-async zone

  Map<String, dynamic> task({required bool done}) => {
        'id': '2026-11-16:t1',
        'nodeId': 'n1',
        'title': 'مراجعة الفصل الأول',
        'date': '2026-11-16',
        'minutes': 30,
        'done': done,
      };

  testWidgets('task counts update live after the task is completed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'dash_${DateTime.now().microsecondsSinceEpoch}');
      final opened = LocalStore.fromBox(box);
      await opened.writeRecords(StudyPlan.key, [task(done: false)]);
      return opened;
    }))!;

    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding
    expect(inSummary('0 / 1'), findsOneWidget);

    // Completing the task through the store (as Home does) must refresh the
    // dashboard without reopening it.
    await tester
        .runAsync(() => store.writeRecords(StudyPlan.key, [task(done: true)]));
    await settleStorage(tester, rounds: 6);

    expect(inSummary('0 / 1'), findsNothing);
    expect(inSummary('1 / 1'), findsOneWidget);
  });

  testWidgets('a missing plan record opens without an error message',
      (tester) async {
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'dash_missing_${DateTime.now().microsecondsSinceEpoch}');
      return LocalStore.fromBox(box);
    }))!;

    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding

    expect(tester.takeException(), isNull);
    expect(
        find.textContaining('تعذر قراءة بيانات لوحة المتابعة'), findsNothing);
  });

  testWidgets(
      'a corrupt plan record shows a recovery message and is not overwritten',
      (tester) async {
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'dash_corrupt_${DateTime.now().microsecondsSinceEpoch}');
      final opened = LocalStore.fromBox(box);
      await opened.write(StudyPlan.key, 'not-a-json-list');
      return opened;
    }))!;

    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding

    expect(
        find.textContaining('تعذر قراءة بيانات لوحة المتابعة'), findsOneWidget);
    // The unreadable record stays exactly as it was; nothing is deleted or replaced.
    expect(store.read(StudyPlan.key), 'not-a-json-list');
  });

  testWidgets(
      'the dashboard shows the same counts after being closed and reopened',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'dash_reopen_${DateTime.now().microsecondsSinceEpoch}');
      final opened = LocalStore.fromBox(box);
      await opened.writeRecords(StudyPlan.key, [task(done: true)]);
      return opened;
    }))!;

    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding
    expect(inSummary('1 / 1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding

    expect(inSummary('1 / 1'), findsOneWidget);
  });

  testWidgets(
      'a plan row with an invalid done value shows a notice, keeps the screen, and leaves the rows unchanged',
      (tester) async {
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'dash_invalid_${DateTime.now().microsecondsSinceEpoch}');
      final opened = LocalStore.fromBox(box);
      await opened.writeRecords(StudyPlan.key, [
        task(done: false),
        {...task(done: false), 'id': '2026-11-16:t2', 'done': 'true'},
      ]);
      return opened;
    }))!;
    final rawBefore = store.read(StudyPlan.key);

    await tester
        .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
    await settleStorage(tester, rounds: 6); // asynchronous local decoding

    expect(find.textContaining('سجل الخطة يحتوي على بيانات غير صالحة'),
        findsOneWidget);
    expect(find.textContaining('حالة إنجاز غير صالحة'), findsOneWidget);
    expect(
        find.textContaining('تعذر قراءة بيانات لوحة المتابعة'), findsNothing);
    expect(store.read(StudyPlan.key), rawBefore);
  });
}
