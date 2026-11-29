import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

/// Section 01 item 05 (المهام العاجلة): ordering and missing-field cases checked by hand.
void main() {
  final now = DateTime(2026, 11, 13, 15, 30);

  test('urgent tasks are the overdue ones, oldest first', () {
    final urgent = HomeHub.urgent([
      {'id': 'n1', 'date': '2026-11-12', 'done': false},
      {'id': 'n2', 'date': '2026-11-09', 'done': false},
      {
        'id': 'n3',
        'date': '2026-11-13',
        'done': false
      }, // due today: not urgent
      {'id': 'n4', 'date': '2026-11-11'}, // no done field: still unfinished
      {'id': 'n5', 'date': null, 'done': false}, // no date: excluded
    ], now);
    expect(urgent.map((e) => e['id']).toList(), ['n2', 'n4', 'n1']);
  });

  test(
      'a non-boolean done value stays visible as unfinished, so an overdue task is never hidden',
      () {
    final urgent = HomeHub.urgent([
      {'id': 'n6', 'date': '2026-11-10', 'done': 'true'},
    ], now);
    expect(urgent.map((e) => e['id']).toList(), ['n6']);
  });

  test('urgent returns copies, so the source task rows are not changed', () {
    final source = [
      {'id': 'n1', 'date': '2026-11-12', 'done': false},
    ];
    final urgent = HomeHub.urgent(source, now);
    urgent.first['done'] = true;
    expect(source.first['done'], false);
  });
}
