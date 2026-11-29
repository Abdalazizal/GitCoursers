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
      'every assistant menu entry has a focus; summary and questions are '
      'declared unavailable', () {
    for (final id in HomeSectionLinks.byChild.entries
        .where((e) => e.value == LinkedScreen.assistant)
        .map((e) => e.key)) {
      expect(HomeSectionLinks.assistantFocus.containsKey(id), isTrue,
          reason: id);
    }
    expect(AssistantHubScreen.available(AssistantFocus.summarize), isFalse);
    expect(AssistantHubScreen.available(AssistantFocus.questions), isFalse);
    expect(AssistantHubScreen.available(AssistantFocus.sources), isTrue);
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

  testWidgets('summary says plainly it does not exist and offers the studio',
      (tester) async {
    await open(tester, AssistantFocus.summarize);
    expect(find.text('لا توجد أداة تلخيص آلي مستقلة'), findsOneWidget);
    expect(find.text('استوديو الملخصات'), findsOneWidget);
  });

  testWidgets('privacy lists what is sent', (tester) async {
    await open(tester, AssistantFocus.privacy);
    expect(find.textContaining('لا يُرسل اسمك ولا بريدك ولا درجاتك'),
        findsOneWidget);
  });
}
