import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/labs/lab_workspace_screen.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'short wide lab windows collapse analytics instead of overflowing',
      (tester) async {
    tester.view.physicalSize = const Size(1180, 630);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final dir = Directory.systemTemp.createTempSync('v397_labs_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        final box = await Hive.openBox<String>('lab_short_v397');
        return LocalStore.fromBox(box);
      }))!;
      await tester.pumpWidget(
          MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 0)));
      await tester.pumpAndSettle();
      expect(find.text('مؤشرات المختبر والتحكم في العرض'), findsOneWidget);
      await tester.tap(find.text('مؤشرات المختبر والتحكم في العرض'));
      await tester.pumpAndSettle();
      expect(find.text('مختبرات التطبيق العملية'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
