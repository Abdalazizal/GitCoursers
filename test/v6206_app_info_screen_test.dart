import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/app_version.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/settings/app_info_screen.dart';

import 'support/widget_hive.dart';

void main() {
  WidgetHive.register();

  test('version constant matches pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':').last.trim(), AppVersion.label);
  });

  test('diagnostics contain no account identifiers', () {
    final text = AppInfoScreen.diagnostics(cloud: false, signedInScope: true);
    expect(text, contains(AppVersion.label));
    expect(text, contains('وضع محلي'));
    expect(text, contains('حساب مسجّل'));
    expect(text, isNot(contains('@')));
  });

  Future<LocalStore> store(WidgetTester tester) async {
    final dir = WidgetHive.tempDir('app_info_');
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('app_info'));
    }))!;
  }

  testWidgets('opens on the requested tab and copies support info',
      (tester) async {
    final s = await store(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(MaterialApp(
        home: AppInfoScreen(
            store: s,
            initialTab: AppInfoScreen.supportTab,
            cloudReady: false)));
    await tester.pumpAndSettle();
    expect(find.text('معلومات الدعم'), findsOneWidget);
    await tester.tap(find.text('نسخ معلومات الدعم'));
    await tester.pumpAndSettle();
    expect(copied, contains('الإصدار: ${AppVersion.label}'));
    expect(find.textContaining('لا تتضمن بيانات شخصية'), findsOneWidget);

    await tester.tap(find.text('حول التطبيق'));
    await tester.pumpAndSettle();
    expect(find.text(AppVersion.label), findsOneWidget);
    expect(find.text('تراخيص المكونات مفتوحة المصدر'), findsOneWidget);

    await tester.tap(find.text('اللغة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('يدعم واجهة عربية فقط'), findsOneWidget);
  });
}
