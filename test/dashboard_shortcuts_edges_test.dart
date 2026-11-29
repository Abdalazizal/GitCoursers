import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_shortcuts.dart';

/// Section 01 item 08 (اختصارات مخصصة): label limits, move and unknown-id rules checked by hand.
void main() {
  test(
      'labels are empty when missing or blank, and a cut label never ends with a space',
      () {
    expect(DashboardShortcuts.cleanLabel(null), '');
    expect(DashboardShortcuts.cleanLabel('   '), '');
    // 19 letters, a space, then 2 more letters: the 20-character cut ends on the space, which is trimmed.
    expect(DashboardShortcuts.cleanLabel('abcdefghijklmnopqrs zz'),
        'abcdefghijklmnopqrs');
    // Exactly 20 characters is kept whole.
    expect(DashboardShortcuts.cleanLabel('abcdefghijklmnopqrst'),
        'abcdefghijklmnopqrst');
  });

  test('move shifts an item by more than one place and ignores unknown ids',
      () {
    expect(DashboardShortcuts.move(['a', 'b', 'c'], 'a', 2), ['b', 'c', 'a']);
    expect(DashboardShortcuts.move(['a', 'b', 'c'], 'z', 1), ['a', 'b', 'c']);
    expect(DashboardShortcuts.move(['a', 'b', 'c'], 'c', 1), ['a', 'b', 'c']);
  });

  test(
      'order drops unknown ids and keeps a hidden default out without appending it',
      () {
    final order = DashboardShortcuts.order([
      {'id': 'nope'},
      {'id': 'graph', 'hidden': true},
    ]);
    expect(order, ['insights', 'workspace', 'performance', 'progress']);
  });

  test(
      'hidden ids and styles ignore unknown ids and fall back for missing values',
      () {
    final records = <Map<String, dynamic>>[
      {'id': 'nope', 'hidden': true},
      {'id': 'graph', 'hidden': true},
      {'id': 'search', 'hidden': false},
    ];
    expect(DashboardShortcuts.hiddenIds(records), {'graph'});
    expect(
        DashboardShortcuts.styles([
          {'id': 'graph', 'color': 'pink', 'label': null}
        ]),
        {
          'graph': {'label': '', 'color': 'default'}
        });
  });

  test(
      'encode writes positions, and encodeDetailed skips a hidden id that is also visible',
      () {
    expect(DashboardShortcuts.encode(['a', 'b']), [
      {'id': 'a', 'position': 0},
      {'id': 'b', 'position': 1}
    ]);
    expect(
        DashboardShortcuts.encodeDetailed([
          {'id': 'graph', 'label': '  ', 'color': 'default'}
        ], {
          'graph',
          'insights'
        }),
        [
          {'id': 'graph', 'position': 0},
          {'id': 'insights', 'position': 1, 'hidden': true},
        ]);
  });
}
