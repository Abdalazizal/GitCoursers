import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:smart_horizons_academy/core/projects/project_tracker.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/projects/project_tracker_screen.dart';

/// Runs on a device or emulator (not in flutter test on the host):
///   flutter test integration_test/project_workflow_flow_test.dart -d DEVICE_ID
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('project_flow_');
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<LocalStore> seededStore(WidgetTester tester) async {
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'project_flow_${DateTime.now().microsecondsSinceEpoch}');
      final store = LocalStore.fromBox(box);
      final project = ProjectTracker.createProject(
          id: 'P1', title: 'مشروع اختبار', now: DateTime.utc(2026, 11, 1));
      await store.writeRecords(ProjectTracker.projectsKey, [project]);
      await store.writeRecords(ProjectTracker.tasksKey, []);
      return store;
    }))!;
  }

  testWidgets('moving a project from idea to planning is persisted',
      (tester) async {
    final store = await seededStore(tester);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: ProjectTrackerScreen(store: store))));
    await tester.pumpAndSettle();

    expect(find.textContaining('مشروع اختبار'), findsWidgets);
    expect(find.textContaining('سير العمل: فكرة'), findsOneWidget);

    await tester.tap(find.byTooltip('الانتقال التالي').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('مخطط').last);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    expect(find.textContaining('سير العمل: مخطط'), findsOneWidget);
    final saved = store.readRecords(ProjectTracker.projectsKey);
    expect(saved.single['workflow'], 'planning');
  });

  testWidgets('an idea cannot be jumped straight to completed', (tester) async {
    final store = await seededStore(tester);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: ProjectTrackerScreen(store: store))));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('الانتقال التالي').first);
    await tester.pumpAndSettle();
    expect(find.text('مكتمل'), findsNothing);
    expect(find.text('مخطط'), findsOneWidget);
  });
}
