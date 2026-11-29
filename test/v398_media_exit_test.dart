import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/workspace/media_studio.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'the media studio lets the user return after a safe local checkpoint',
      (tester) async {
    final directory = await Directory.systemTemp.createTemp('sh_v398_exit_');
    late LocalStore store;
    try {
      final box = await tester.runAsync(() async {
        Hive.init(directory.path);
        return Hive.openBox<String>('media_exit_v398');
      });
      store = LocalStore.fromBox(box!);
      await tester.binding.setSurfaceSize(const Size(1300, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
        body: Builder(
            builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => MediaStudio(store: store))),
                  child: const Text('افتح استوديو الوسائط'),
                )),
      )));
      await tester.tap(find.text('افتح استوديو الوسائط'));
      await tester.pumpAndSettle();
      expect(find.text('قاعة التعلم · استوديو الوسائط'), findsOneWidget);

      // The first pop attempt triggers the async journal checkpoint. Once
      // it succeeds, the next frame permits exactly one Navigator.pop().
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('افتح استوديو الوسائط'), findsOneWidget);
      expect(find.text('قاعة التعلم · استوديو الوسائط'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (directory.existsSync()) await directory.delete(recursive: true);
    }
  });
}
