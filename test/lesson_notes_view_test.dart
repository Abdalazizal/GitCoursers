import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';

void main() {
  final record = <String, dynamic>{
    'notes': [
      {
        'id': 'a',
        'archived': false,
        'paragraph': 0,
        'sourceVersion': 'v1',
        'text': 'أ'
      },
      {
        'id': 'b',
        'archived': true,
        'paragraph': 1,
        'sourceVersion': 'v1',
        'text': 'ب'
      },
      {
        'id': 'c',
        'archived': false,
        'paragraph': 2,
        'sourceVersion': 'v2',
        'text': 'ج'
      },
      'not a note',
    ],
  };

  List<String> ids(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) r['id'] as String];

  test('live notes show newest first and skip damaged entries', () {
    expect(ids(LessonReading.notesFor(record, archived: false)), ['c', 'a']);
  });

  test('archived notes are listed only when the archive view is chosen', () {
    expect(ids(LessonReading.notesFor(record, archived: true)), ['b']);
  });

  test('a missing record or a record without notes has nothing to show', () {
    expect(LessonReading.notesFor(null, archived: false), isEmpty);
    expect(LessonReading.notesFor({}, archived: true), isEmpty);
  });

  test(
      'the returned notes are copies; changing them leaves the saved record unchanged',
      () {
    final rows = LessonReading.notesFor(record, archived: false);
    rows.first['text'] = 'تغيّر';
    expect(((record['notes'] as List)[2] as Map)['text'], 'ج');
  });

  test(
      'a note is from an older version when its source version differs from the lesson update',
      () {
    final older = {'sourceVersion': 'v1'};
    final current = {'sourceVersion': 'v2'};
    expect(LessonReading.fromOlderVersion(older, 'v2'), isTrue);
    expect(LessonReading.fromOlderVersion(current, 'v2'), isFalse);
  });
}
