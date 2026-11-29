import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_shortcuts.dart';

void main() {
  test('a hidden default keeps its record and is not appended again', () {
    final records = [
      {'id': 'graph', 'position': 0, 'hidden': true},
    ];
    expect(DashboardShortcuts.order(records),
        ['insights', 'workspace', 'performance', 'progress']);
    expect(DashboardShortcuts.hiddenIds(records), {'graph'});
  });

  test(
      'an action added by the learner keeps its saved position and never gets appended',
      () {
    final records = [
      {'id': 'search', 'position': 0},
      {'id': 'insights', 'position': 1},
    ];
    expect(DashboardShortcuts.order(records), [
      'search',
      'insights',
      'graph',
      'workspace',
      'performance',
      'progress'
    ]);
    expect(
        DashboardShortcuts.order([
          {'id': 'focus', 'hidden': true}
        ]),
        ['graph', 'insights', 'workspace', 'performance', 'progress']);
  });

  test('unknown ids are dropped from the order, labels and hidden set', () {
    final records = [
      {'id': 'unknown', 'label': 'x', 'hidden': true},
      {'id': 'focus', 'label': 'ابدأ'},
    ];
    expect(DashboardShortcuts.order(records).contains('unknown'), isFalse);
    expect(DashboardShortcuts.hiddenIds(records), isEmpty);
    expect(DashboardShortcuts.styles(records).containsKey('unknown'), isFalse);
  });

  test('labels are trimmed and capped; invalid colours fall back to default',
      () {
    expect(DashboardShortcuts.cleanLabel(null), '');
    expect(DashboardShortcuts.cleanLabel('   '), '');
    expect(DashboardShortcuts.cleanLabel('  ابدأ  '), 'ابدأ');
    expect(DashboardShortcuts.cleanLabel('a' * 25).length,
        DashboardShortcuts.maxLabelLength);
    final styles = DashboardShortcuts.styles([
      {'id': 'focus', 'label': 'ابدأ', 'color': 'red'},
      {'id': 'graph', 'color': 'pink'},
    ]);
    expect(styles['focus'], {'label': 'ابدأ', 'color': 'red'});
    expect(styles['graph'], {'label': '', 'color': 'default'});
  });

  test(
      'encodeDetailed stores label and colour only when set, and hidden ids after visible ones',
      () {
    final encoded = DashboardShortcuts.encodeDetailed([
      {'id': 'focus', 'label': 'ابدأ', 'color': 'red'},
      {'id': 'graph', 'label': '', 'color': 'default'},
    ], {
      'insights',
      'focus',
      'unknown'
    });
    expect(encoded, [
      {'id': 'focus', 'position': 0, 'label': 'ابدأ', 'color': 'red'},
      {'id': 'graph', 'position': 1},
      {'id': 'insights', 'position': 2, 'hidden': true},
    ]);
  });

  test(
      'a saved detailed list reads back with the same order, styles and hidden set',
      () {
    final encoded = DashboardShortcuts.encodeDetailed([
      {'id': 'focus', 'label': 'ابدأ', 'color': 'red'},
      {'id': 'graph', 'label': '', 'color': 'default'},
    ], {
      'insights'
    });
    expect(DashboardShortcuts.order(encoded),
        ['focus', 'graph', 'workspace', 'performance', 'progress']);
    expect(DashboardShortcuts.hiddenIds(encoded), {'insights'});
    expect(DashboardShortcuts.styles(encoded)['focus'],
        {'label': 'ابدأ', 'color': 'red'});
  });
}
