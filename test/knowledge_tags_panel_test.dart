import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/knowledge/knowledge_studio_screen.dart';
import 'support/widget_hive.dart';

void main() {
  late Directory dir;
  final at = DateTime.utc(2026, 11, 14, 10);

  setUp(() {
    dir = WidgetHive.tempDir('tags_panel_');
  });

  WidgetHive.register(); // closes Hive outside the fake-async zone

  Future<LocalStore> openStore(WidgetTester tester) async {
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'tags_${DateTime.now().microsecondsSinceEpoch}');
      return LocalStore.fromBox(box);
    }))!;
  }

  testWidgets('tags tab shows the empty state when no summary has tags',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    await tester.pumpWidget(
        MaterialApp(home: KnowledgeStudioScreen(store: store, initialTab: 4)));
    await tester.pumpAndSettle();

    expect(find.textContaining('لا توجد وسوم بعد'), findsOneWidget);
  });

  testWidgets('tags tab counts tags and tapping one toggles its filter',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = await openStore(tester);
    final a = KnowledgeStudio.create(
        id: 'n1',
        title: 'أ',
        markdown: 'x',
        sourceRef: 'مصدر',
        folder: 'علوم',
        tags: ['فيزياء', 'علوم'],
        now: at);
    final b = KnowledgeStudio.create(
        id: 'n2',
        title: 'ب',
        markdown: 'y',
        sourceRef: 'مصدر',
        folder: 'علوم',
        tags: ['فيزياء'],
        now: at);
    await tester
        .runAsync(() => store.writeRecords(KnowledgeStudio.key, [a, b]));

    await tester.pumpWidget(
        MaterialApp(home: KnowledgeStudioScreen(store: store, initialTab: 4)));
    await tester.pumpAndSettle();

    expect(
        find.text('الوسوم: 2. اضغط وسمًا لتصفية الملخصات به.'), findsOneWidget);
    expect(find.text('فيزياء (2)'), findsOneWidget);
    expect(find.text('علوم (1)'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.tap(find.text('فيزياء (2)'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);
  });
}
