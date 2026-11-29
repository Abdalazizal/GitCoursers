import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/learner_dashboard_screen.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'empty student data shows a real dashboard rather than a blank route',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('v395_dashboard_');
    try {
      await tester.binding.setSurfaceSize(const Size(1200, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        return LocalStore.fromBox(await Hive.openBox<String>('test_dash_v395'));
      }))!;
      await tester
          .pumpWidget(MaterialApp(home: LearnerDashboardScreen(store: store)));
      // The first frame is explicit; no white empty body before local decoding.
      expect(find.text('لوحة متابعة الطالب'), findsOneWidget);
      // Local decoding completes asynchronously after the first frame.
      await settleStorage(tester, rounds: 6);
      expect(tester.takeException(), isNull);
      expect(find.text('ملخص دراستك'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
