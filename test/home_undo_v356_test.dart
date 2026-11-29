import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_undo.dart';

void main() {
  test('single-task undo preserves later edits to other tasks', () {
    final before = <Map<String, dynamic>>[
      {'id': 'one', 'title': 'A', 'done': false},
      {'id': 'two', 'title': 'B', 'done': false},
    ];
    final after = <Map<String, dynamic>>[
      {'id': 'one', 'title': 'A', 'done': true},
      {'id': 'two', 'title': 'B', 'done': false},
    ];
    final changed = <Map<String, dynamic>>[
      {'id': 'one', 'title': 'A', 'done': true},
      {'id': 'two', 'title': 'B updated', 'done': false},
    ];
    final restored = HomeUndo.restoreTask(
        before: before, after: after, current: changed, id: 'one');
    expect(restored.first['done'], false);
    expect(restored.last['title'], 'B updated');
    expect(after.first['done'], true);
  });
  test('do not undo after the same task was edited again', () {
    final before = <Map<String, dynamic>>[
      {'id': 'one', 'done': false}
    ];
    final after = <Map<String, dynamic>>[
      {'id': 'one', 'done': true}
    ];
    expect(
        () => HomeUndo.restoreTask(
            before: before,
            after: after,
            current: [
              {'id': 'one', 'done': true, 'title': 'changed'}
            ],
            id: 'one'),
        throwsStateError);
  });
}
