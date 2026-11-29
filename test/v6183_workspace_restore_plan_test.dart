import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/workspace_restore_plan.dart';

void main() {
  test(
      'migration preview counts adds, changes, removals, unchanged and ignores absent sections',
      () {
    final p = WorkspaceRestorePlan.inspect({
      'notes': [
        {'id': 'a', 'title': 'new'},
        {'id': 'b'},
        {'id': 'new'}
      ]
    }, {
      'notes': '[{"id":"a","title":"old"},{"id":"b"},{"id":"removed"}]',
      'other': '[{"id":"keep"}]'
    });
    expect(p.added, 1);
    expect(p.changed, 1);
    expect(p.removed, 1);
    expect(p.sections.single.same, 1);
  });
  test('empty collection is explicit deletion; missing baseline rejected', () {
    expect(
        WorkspaceRestorePlan.inspect({'x': []}, {'x': '[{"id":"a"}]'}).removed,
        1);
    expect(() => WorkspaceRestorePlan.inspect({'x': []}, {}),
        throwsFormatException);
  });
  test('invalid or duplicate local IDs cannot be silently replaced', () {
    expect(
        () => WorkspaceRestorePlan.inspect(
            {'x': []}, {'x': '[{"id":"a"},{"id":"a"}]'}),
        throwsFormatException);
  });
  test('legacy ID-less settings remain inspectable', () {
    final p = WorkspaceRestorePlan.inspect({
      'stage3_planner_settings': [
        {'id': 'settings', 'value': 1}
      ]
    }, {
      'stage3_planner_settings': '[{"value":1}]'
    });
    expect(p.sections.single.same, 1);
  });
}
