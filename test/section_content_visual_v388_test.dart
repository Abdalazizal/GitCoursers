import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/catalog/section_view_preferences.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/section_content_screen.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late LocalStore store;

  setUp(() async {
    directory = WidgetHive.tempDir('sh_v388_visual_');
    Hive.init(directory.path);
    final box = await Hive.openBox<String>(
        'visual_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box);
    await store.writeRecords('section_content_section_04_section_04_item_03', [
      {
        'id': '1',
        'title': 'ملخص أ',
        'body': 'موضوع',
        'status': 'new',
        'priority': 2,
        'updatedAt': '2026-11-15T11:00:00Z'
      },
      {
        'id': '2',
        'title': 'ملخص ب',
        'body': 'موضوع',
        'status': 'active',
        'priority': 1,
        'updatedAt': '2026-11-15T11:00:00Z'
      },
      {
        'id': '3',
        'title': 'ملخص ج',
        'body': 'موضوع',
        'status': 'done',
        'priority': 2,
        'updatedAt': '2026-11-15T11:00:00Z'
      },
    ]);
  });

  WidgetHive.register(); // closes Hive outside the fake-async zone

  Widget screen() => MaterialApp(
      theme: ThemeData.dark(),
      home: SectionContentScreen(
          store: store,
          sectionId: 'section_04',
          childId: 'section_04_item_03',
          title: 'القوالب',
          accentColor: Colors.teal));

  testWidgets('Status chart uses stored records and reveals a matching filter',
      (tester) async {
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('تحليل حالات السجلات'), findsOneWidget);
    expect(find.text('ملخص أ'), findsOneWidget);
    expect(find.text('ملخص ب'), findsOneWidget);
    expect(find.text('ملخص ج'), findsOneWidget);
    await tester.ensureVisible(find.text('قيد العمل').last);
    await tester.tap(find.text('قيد العمل').last);
    await tester.pumpAndSettle();
    expect(find.text('ملخص ب'), findsOneWidget);
    expect(find.text('ملخص أ'), findsNothing);
    expect(find.text('ملخص ج'), findsNothing);
    expect(store.readRecords('section_content_section_04_section_04_item_03'),
        hasLength(3));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Grid visual layout persists using existing section profile',
      (tester) async {
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خيارات عرض السجلات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بطاقات شبكية').last);
    await settleStorage(tester); // let the Hive write finish in real time
    final saved = SectionViewPreferences.read(
        store.readRecords(SectionViewPreferences.key), 'section_04');
    expect(saved.layout, 'grid');
    expect(store.readRecords('section_content_section_04_section_04_item_03'),
        hasLength(3));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
