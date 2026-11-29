import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/workspace/cloud_sync_screen.dart';

import 'support/widget_hive.dart';

/// V6.206 functional sweep: without Firebase (local mode) the cloud sync
/// screen threw "[core/no-app]" while being created and showed a grey error
/// box. It must open, explain why the cloud is unavailable and disable the
/// cloud actions.
void main() {
  WidgetHive.register();
  testWidgets('cloud sync opens in local mode with actions disabled',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('sync_offline_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('sync_offline'));
    }))!;
    await tester.pumpWidget(MaterialApp(
        home: CloudSyncScreen(store: store, keys: const ['stage3_notes'])));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('النسخ السحابي غير متاح الآن'), findsOneWidget);
    final upload = tester.widget<ButtonStyleButton>(find.ancestor(
        of: find.text('رفع نسخة سحابية الآن'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(upload.onPressed, isNull);
  });
}
