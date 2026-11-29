import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/workspace_field_merge.dart';
import 'package:smart_horizons_academy/core/cloud/conflict_resolution.dart';

void main() {
  final local = {
    'id': 'a',
    'title': 'local',
    'field1': 'local body',
    'done': false,
    'revision': 1
  };
  final remote = {
    'id': 'a',
    'title': 'cloud',
    'field1': 'cloud body',
    'done': true,
    'revision': 2
  };
  test('only simple selected fields are replaced', () {
    expect(WorkspaceFieldMerge.differences('stage3_tasks', local, remote),
        containsAll(['title', 'field1', 'done']));
    expect(
        WorkspaceFieldMerge.apply(
            'stage3_tasks', local, remote, {'field1', 'done'}),
        {
          'id': 'a',
          'title': 'local',
          'field1': 'cloud body',
          'done': true,
          'revision': 1
        });
  });
  test('protected or missing fields and structural sections cannot merge', () {
    expect(
        WorkspaceFieldMerge.differences(
            'academy_curriculum_nodes_v1', local, remote),
        isEmpty);
    expect(
        () => WorkspaceFieldMerge.apply(
            'stage3_tasks', local, remote, {'revision'}),
        throwsFormatException);
    expect(
        () => WorkspaceFieldMerge.apply(
            'stage3_tasks', local, {'id': 'a'}, {'title'}),
        throwsFormatException);
  });
  test(
      'record choices preserve unrelated rows and avoid composite-key collisions',
      () {
    expect(WorkspaceFieldMerge.key('a::b', 'c'),
        isNot(WorkspaceFieldMerge.key('a', 'b::c')));
    final key = WorkspaceFieldMerge.key('stage3_tasks', 'a');
    final out = ConflictResolution.applyChoices(
        {
          'stage3_tasks': [
            local,
            {'id': 'local'}
          ]
        },
        {
          'stage3_tasks': [
            remote,
            {'id': 'cloud'}
          ]
        },
        WorkspaceConflictChoices({
          key: 'fields'
        }, {
          key: {'title'}
        }));
    expect(out['stage3_tasks']!.length, 3);
    expect(out['stage3_tasks']!.firstWhere((x) => x['id'] == 'a')['title'],
        'cloud');
  });
}
