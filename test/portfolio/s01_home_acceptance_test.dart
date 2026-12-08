// Acceptance tests for portfolio systems of section 01.
// section_01_item_06 «آخر نشاط»: «إظهار الفرق بين وقت تسجيل الإنجاز ووقت الممارسة الفعلي».
// section_01_item_08 «اختصارات مخصصة»: «لا يظهر إجراء غير مصرح؛ يعمل الاختصار ويعرض حالة النجاح/الفشل».
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/home/home_activity_reference.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_launch_shortcut.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/home_focus_screen.dart';
import 'package:smart_horizons_academy/features/home/home_module_screen.dart';

import '../support/widget_hive.dart';

void main() {
  shortcutTests();
  group(
      'section_01_item_06 آخر نشاط: إظهار الفرق بين وقت تسجيل الإنجاز ووقت الممارسة الفعلي',
      () {
    final focus = <Map<String, dynamic>>[
      {
        'id': 'f1',
        'title': 'جلسة تركيز',
        'startedAt': '2026-12-08T08:00:00.000Z',
        'endedAt': '2026-12-08T08:45:00.000Z',
        'seconds': 2700,
      }
    ];
    final tasks = <Map<String, dynamic>>[
      {
        'id': 't1',
        'title': 'مراجعة',
        'done': true,
        'completedAt': '2026-12-08T10:00:00.000Z',
        'date': '2026-12-08',
      }
    ];

    List<Map<String, dynamic>> events() => HomeHub.activity(
        tasks: tasks,
        progress: const [],
        nodes: const [],
        assessments: const [],
        focus: focus);

    test('a focus session carries both its practice start and its record time',
        () {
      final event = events().firstWhere((e) => e['type'] == 'focus');
      expect(event['timestamp'], '2026-12-08T08:45:00.000Z');
      expect(event['practiceAt'], '2026-12-08T08:00:00.000Z');
      expect(HomeHub.recordingGap(event), 'سُجّل بعد بدء الممارسة بـ 45 دقيقة');
    });

    test('an event without a known practice time does not invent one', () {
      final event = events().firstWhere((e) => e['type'] == 'task');
      expect(event.containsKey('practiceAt'), isFalse);
      expect(HomeHub.recordingGap(event), isNull);
    });

    test('a practice time after the record time is dropped as invalid', () {
      final odd = HomeHub.activity(
          tasks: const [],
          progress: const [],
          nodes: const [],
          assessments: const [],
          focus: [
            {...focus.single, 'startedAt': '2026-12-08T09:00:00.000Z'}
          ]).single;
      expect(odd.containsKey('practiceAt'), isFalse);
    });

    test('long gaps are stated in hours and days', () {
      expect(
          HomeHub.recordingGap({
            'timestamp': '2026-12-08T12:00:00.000Z',
            'practiceAt': '2026-12-08T08:00:00.000Z'
          }),
          'سُجّل بعد بدء الممارسة بـ 4 ساعة');
      expect(
          HomeHub.recordingGap({
            'timestamp': '2026-12-11T08:00:00.000Z',
            'practiceAt': '2026-12-08T08:00:00.000Z'
          }),
          'سُجّل بعد بدء الممارسة بـ 3 يوم');
    });

    test('the focus event opens its original session through the practice time',
        () {
      final event = events().firstWhere((e) => e['type'] == 'focus');
      final target = HomeActivityReference.resolve(
          event: event,
          tasks: tasks,
          nodes: const [],
          progress: const [],
          assessments: const [],
          focus: focus);
      expect(target, isNotNull);
    });
  });
}

/// section_01_item_08 «اختصارات مخصصة»: only known actions run, and a refused
/// run always says why instead of doing nothing.
void shortcutTests() {
  group(
      'section_01_item_08 اختصارات مخصصة: لا يظهر إجراء غير مصرح؛ يعمل الاختصار ويعرض حالة النجاح/الفشل',
      () {
    late Directory dir;
    WidgetHive.register();
    setUp(() => dir = WidgetHive.tempDir('shortcut_acceptance_'));

    Future<LocalStore> open(WidgetTester tester,
            {List<String>? shortcuts, bool lesson = false}) async =>
        (await tester.runAsync(() async {
          Hive.init(dir.path);
          final store = LocalStore.fromBox(await Hive.openBox<String>(
              'shortcuts_${DateTime.now().microsecondsSinceEpoch}'));
          if (shortcuts != null) {
            await store.writeRecords(HomeHub.settingsKey, [
              {'id': 'home_preferences', 'shortcuts': shortcuts}
            ]);
          }
          if (lesson) {
            await store.writeRecords(LearningGraph.key, [
              {'id': 'n1', 'title': 'درس الشبكات', 'level': 5}
            ]);
          }
          return store;
        }))!;

    Future<void> pump(WidgetTester tester, LocalStore store,
        {String? launch}) async {
      await tester.binding.setSurfaceSize(const Size(900, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
          home: HomeModuleScreen(
              store: store,
              appearance: Appearance(store),
              moduleId: 'section_01_item_08',
              title: 'اختصارات مخصصة',
              launchShortcut: launch)));
      await settleStorage(tester);
    }

    test('the launcher can start only its four known actions', () {
      expect(HomeLaunchShortcut.allowed,
          {'add_task', 'search', 'open_lesson', 'dashboard'});
      for (final id in HomeLaunchShortcut.allowed) {
        expect(HomeLaunchShortcut.validId(id), id);
      }
      for (final bad in ['doctor', 'focus', 'DROP TABLE', '', 7, null]) {
        expect(HomeLaunchShortcut.validId(bad), isNull, reason: '$bad');
      }
    });

    testWidgets('a launcher shortcut that cannot run says why', (tester) async {
      final store = await open(tester);
      await pump(tester, store, launch: 'open_lesson');
      expect(find.text('تعذر تشغيل «فتح درس»: لا توجد دروس محفوظة بعد'),
          findsOneWidget);
    });

    testWidgets('search without the global search is refused with its reason',
        (tester) async {
      final store = await open(tester);
      await pump(tester, store, launch: 'search');
      expect(
          find.text(
              'تعذر تشغيل «بحث في الأكاديمية»: البحث غير متاح من هذه الشاشة'),
          findsOneWidget);
    });

    testWidgets('a launcher shortcut that can run opens its action',
        (tester) async {
      final store = await open(tester, lesson: true);
      await pump(tester, store, launch: 'open_lesson');
      expect(find.text('اختر درساً'), findsOneWidget);
      expect(find.text('درس الشبكات'), findsOneWidget);
    });

    testWidgets(
        'in the list an unavailable shortcut is disabled with its reason and an available one opens',
        (tester) async {
      final store = await open(tester, shortcuts: ['search', 'focus']);
      await pump(tester, store);
      ListTile tile(String id) => tester.widget<ListTile>(find
          .byWidgetPredicate((w) => w is ListTile && w.key == ValueKey(id)));
      expect(tile('search').enabled, isFalse);
      expect(tile('search').onTap, isNull);
      expect(find.textContaining('البحث غير متاح من هذه الشاشة'), findsWidgets);
      expect(tile('focus').enabled, isTrue);
      expect(tile('focus').onTap, isNotNull);

      await tester.tap(find.byWidgetPredicate(
          (w) => w is ListTile && w.key == const ValueKey('focus')));
      await settleStorage(tester);
      expect(find.byType(HomeFocusScreen), findsOneWidget);
    });
  });
}
