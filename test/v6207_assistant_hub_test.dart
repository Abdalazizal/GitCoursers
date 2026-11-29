import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_hub_screen.dart';
import 'package:smart_horizons_academy/features/home/home_section_links.dart';

import 'support/widget_hive.dart';

void main() {
  WidgetHive.register();

  Future<void> open(WidgetTester tester, AssistantFocus focus) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('assistant_hub_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(
          await Hive.openBox<String>('hub_${focus.name}'));
    }))!;
    await tester.pumpWidget(
        MaterialApp(home: AssistantHubScreen(store: store, focus: focus)));
    await tester.pumpAndSettle();
  }

  test(
      'every assistant menu entry has a focus and leads to a working '
      'feature', () {
    for (final id in HomeSectionLinks.byChild.entries
        .where((e) => e.value == LinkedScreen.assistant)
        .map((e) => e.key)) {
      expect(HomeSectionLinks.assistantFocus.containsKey(id), isTrue,
          reason: id);
    }
    for (final focus in AssistantFocus.values) {
      expect(AssistantHubScreen.available(focus), isTrue, reason: focus.name);
    }
  });

  testWidgets('conversations lead to the lesson path', (tester) async {
    await open(tester, AssistantFocus.conversations);
    expect(find.text('اختر برنامجك ثم الدرس'), findsOneWidget);
    expect(find.textContaining('من نص الدرس المنشور فقط'), findsOneWidget);
  });

  testWidgets('search states it is word matching, not semantic',
      (tester) async {
    await open(tester, AssistantFocus.search);
    expect(find.textContaining('ليس بحثًا دلاليًا'), findsOneWidget);
  });

  testWidgets('summary explains the lesson summary and its local fallback',
      (tester) async {
    await open(tester, AssistantFocus.summarize);
    expect(find.text('ملخص الدرس داخل المساعد'), findsOneWidget);
    expect(find.textContaining('ملخصًا استخراجيًا'), findsOneWidget);
    expect(find.text('استوديو الملخصات'), findsOneWidget);
    expect(find.text('اختر برنامجك ثم الدرس'), findsOneWidget);
  });

  testWidgets('questions explain practice mode, not a graded test',
      (tester) async {
    await open(tester, AssistantFocus.questions);
    expect(find.text('أسئلة تدريب من الدرس'), findsOneWidget);
    expect(find.textContaining('لا تُحتسب درجة'), findsOneWidget);
    expect(find.text('بنك الأسئلة'), findsOneWidget);
  });

  testWidgets('privacy lists what is sent', (tester) async {
    await open(tester, AssistantFocus.privacy);
    expect(find.textContaining('لا يُرسل اسمك ولا بريدك ولا درجاتك'),
        findsOneWidget);
  });
}
