import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_context.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_styles.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {'id': '1', 'date': '2026-11-16', 'done': false},
    {'id': '2', 'date': '2026-11-16', 'done': true},
    {'id': '3', 'date': '2026-11-15', 'done': false},
  ];
  final focus = <Map<String, dynamic>>[
    {'endedAt': '2026-11-16T12:00:00Z', 'seconds': 1500},
  ];

  test('planner counts open tasks of today only', () {
    expect(
        HomeShortcutContext.countLabel('planner',
            plan: plan, focus: focus, now: now),
        'مهام اليوم غير المنجزة: 1');
  });

  test('alerts counts overdue open tasks', () {
    expect(
        HomeShortcutContext.countLabel('alerts',
            plan: plan, focus: focus, now: now),
        'مهام متأخرة: 1');
  });

  test('focus counts minutes finished today', () {
    expect(
        HomeShortcutContext.countLabel('focus',
            plan: plan, focus: focus, now: now),
        'تركيز اليوم: 25 دقيقة');
  });

  test('shortcuts without a live count return null', () {
    expect(
        HomeShortcutContext.countLabel('layout',
            plan: plan, focus: focus, now: now),
        isNull);
  });

  test('search needs the global search and open_lesson needs saved lessons',
      () {
    expect(
        HomeShortcutContext.available('search',
            hasSearch: false, hasLessons: true),
        isFalse);
    expect(
        HomeShortcutContext.unavailableReason('search',
            hasSearch: false, hasLessons: true),
        'البحث غير متاح من هذه الشاشة');
    expect(
        HomeShortcutContext.available('open_lesson',
            hasSearch: true, hasLessons: false),
        isFalse);
    expect(
        HomeShortcutContext.unavailableReason('open_lesson',
            hasSearch: true, hasLessons: true),
        isNull);
    expect(
        HomeShortcutContext.available('add_task',
            hasSearch: false, hasLessons: false),
        isTrue);
  });

  test('icon is stored only from the allowed list', () {
    final styles =
        HomeShortcutStyles.withStyle({}, 'planner', {'planner'}, icon: 'bolt');
    expect(styles['planner']?['icon'], 'bolt');
    expect(
        () => HomeShortcutStyles.withStyle({}, 'planner', {'planner'},
            icon: 'skull'),
        throwsFormatException);
    final cleaned = HomeShortcutStyles.normalize({
      'planner': {'icon': 'skull'}
    }, {
      'planner'
    });
    expect(cleaned, isEmpty);
  });

  test('choosing the default icon removes it and keeps a custom label', () {
    final base = HomeShortcutStyles.withStyle({}, 'planner', {'planner'},
        label: 'خطتي', icon: 'chart');
    final reset = HomeShortcutStyles.withStyle(base, 'planner', {'planner'},
        label: 'خطتي', icon: 'default');
    expect(reset['planner'], {'label': 'خطتي'});
  });
}
