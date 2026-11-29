import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  test('backup round-trip preserves records', () {
    final original = {
      'stage3_notes': <Map<String, dynamic>>[
        {'id': '1', 'title': 'درس', 'field0': 'درس', 'field1': 'نص'},
      ]
    };
    final encoded = WorkspaceBackupCodec.encode(original);
    expect(WorkspaceBackupCodec.decode(encoded, original.keys), original);
  });

  test('missing collections are not replaced by empty data', () {
    final encoded = WorkspaceBackupCodec.encode({'stage3_notes': []});
    final decoded =
        WorkspaceBackupCodec.decode(encoded, ['stage3_notes', 'stage3_books']);
    expect(decoded.containsKey('stage3_books'), isFalse);
  });

  test('records without titles from assessment and progress can be restored',
      () {
    final original = <String, List<Map<String, dynamic>>>{
      'stage3_lesson_progress': [
        {'id': 'lesson-a', 'status': 2}
      ],
      'stage3_spaced_review': [
        {'id': 'question-a', 'streak': 2}
      ],
      'stage3_assessment_history': [
        {'id': 'assessment-a', 'percent': 60}
      ],
    };
    expect(
        WorkspaceBackupCodec.decode(
            WorkspaceBackupCodec.encode(original), original.keys),
        original);
  });
  test(
      'duplicate IDs are rejected instead of silently colliding during cloud sync',
      () {
    final encoded = WorkspaceBackupCodec.encode({
      'stage3_lesson_progress': [
        {'id': 'x', 'status': 1},
        {'id': 'x', 'status': 2}
      ],
    });
    expect(
        () => WorkspaceBackupCodec.decode(encoded, ['stage3_lesson_progress']),
        throwsFormatException);
  });

  test(
      'legacy singleton notification settings get deterministic cloud-safe identities',
      () {
    final original = {
      'stage3_planner_settings': <Map<String, dynamic>>[
        {'enabled': true, 'minutesBefore': 15},
      ],
      'stage3_dashboard_settings': <Map<String, dynamic>>[
        {'reviewsEnabled': true},
      ],
    };
    final restored = WorkspaceBackupCodec.decode(
        WorkspaceBackupCodec.encode(original), original.keys);
    expect(restored['stage3_planner_settings']!.single['id'], 'settings');
    expect(restored['stage3_dashboard_settings']!.single['id'], 'settings');
    expect(
        () => WorkspaceBackupCodec.decode(
            WorkspaceBackupCodec.encode({
              'stage3_planner_settings': [
                {'enabled': true},
                {'enabled': false},
              ]
            }),
            ['stage3_planner_settings']),
        throwsFormatException);
  });

  test('invalid records are rejected', () {
    expect(
        () => WorkspaceBackupCodec.decode(
            '{"schemaVersion":3,"collections":{"stage3_notes":[{"title":"x"}]}}',
            ['stage3_notes']),
        throwsFormatException);
  });
}
