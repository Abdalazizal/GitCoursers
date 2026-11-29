import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final original = DateTime.utc(2026, 11, 14, 9);
  final changed = DateTime.utc(2026, 11, 15, 9);
  final source = <String, dynamic>{
    'id': 'lesson-101',
    'body': 'الفقرة الأولى\n\nالفقرة الثانية',
    'updatedAt': original.toIso8601String(),
  };

  Map<String, dynamic> withNote() {
    final initial = LessonReading.checkpoint(source, 0, null,
        now: original, textScale: 1.2, lineHeight: 2.0);
    return LessonReading.addNote(initial,
        noteId: 'n-1',
        text: 'خلاصة أولية',
        quote: 'الفقرة الأولى',
        paragraph: 0,
        sourceVersion: original.toIso8601String(),
        now: original);
  }

  test('add, revise, archive, restore preserve source and stable identity', () {
    final row = withNote();
    expect(LessonReading.validate([row]), isEmpty);
    final before = Map<String, dynamic>.from((row['notes'] as List).single);
    final edited = LessonReading.changeNote(row, 'n-1',
        text: 'خلاصة مُحدّثة', now: changed);
    final note = Map<String, dynamic>.from((edited['notes'] as List).single);
    expect(note['text'], 'خلاصة مُحدّثة');
    for (final key in [
      'id',
      'quote',
      'paragraph',
      'sourceVersion',
      'createdAt'
    ]) {
      expect(note[key], before[key], reason: 'must not overwrite $key');
    }
    expect((row['notes'] as List).single['text'], 'خلاصة أولية',
        reason: 'editing cannot mutate an earlier snapshot');

    final archived =
        LessonReading.changeNote(edited, 'n-1', archived: true, now: changed);
    expect((archived['notes'] as List).single['archived'], true);
    final restored = LessonReading.changeNote(archived, 'n-1',
        archived: false, now: changed);
    expect((restored['notes'] as List).single['archived'], false);
    expect((restored['notes'] as List).single['text'], 'خلاصة مُحدّثة');
    expect(LessonReading.validate([restored]), isEmpty);
  });

  test('checkpoint keeps reader typography, archived notes, and sources', () {
    final old = LessonReading.changeNote(withNote(), 'n-1',
        archived: true, now: changed);
    final next = LessonReading.checkpoint(source, 1, old, now: changed);
    expect(next['paragraph'], 1);
    expect(next['textScale'], 1.2);
    expect(next['lineHeight'], 2.0);
    expect((next['notes'] as List).single['archived'], true);
    expect(LessonReading.validate([next]), isEmpty);
  });

  test('legacy records without new fields still work', () {
    final originalRow = <String, dynamic>{
      'id': 'lesson-101',
      'paragraph': 0,
      'sourceVersion': original.toIso8601String(),
      'notes': [
        {
          'id': 'legacy',
          'text': 'ملاحظة قديمة',
          'quote': 'مقتطف',
          'paragraph': 0,
          'sourceVersion': original.toIso8601String(),
          'createdAt': original.toIso8601String(),
        }
      ],
    };
    expect(LessonReading.validate([originalRow]), isEmpty);
    final modified = LessonReading.changeNote(originalRow, 'legacy',
        text: 'نص جديد', now: changed);
    expect((modified['notes'] as List).single['quote'], 'مقتطف');
    expect(LessonReading.validate([modified]), isEmpty);
  });

  test('reject invalid text, mismatched ids, duplicate notes and overflow', () {
    final row = withNote();
    expect(() => LessonReading.changeNote(row, 'missing', text: 'x'),
        throwsStateError);
    expect(() => LessonReading.changeNote(row, 'n-1', text: '  '),
        throwsFormatException);
    expect(
        () => LessonReading.addNote(row,
            noteId: 'n-1',
            text: 'تكرار',
            quote: 'نص',
            paragraph: 0,
            sourceVersion: original.toIso8601String()),
        throwsFormatException);
    expect(
        LessonReading.validate([
          {...row, 'lineHeight': 5.0}
        ]),
        isNotEmpty);
    expect(
        LessonReading.validate([
          {...row, 'textScale': 0.2}
        ]),
        isNotEmpty);
    expect(
        LessonReading.validate([
          {
            ...row,
            'notes': [
              ...row['notes'] as List,
              for (var i = 0; i < LessonReading.maxNotesPerLesson; i++)
                {'id': 'extra-$i'},
            ]
          }
        ]),
        isNotEmpty);
  });

  test('backup roundtrip retains archived notes and reader preferences', () {
    final row = LessonReading.changeNote(withNote(), 'n-1',
        archived: true, now: changed);
    final snapshot = <String, List<Map<String, dynamic>>>{
      LessonReading.key: [row],
    };
    final decoded = WorkspaceBackupCodec.decode(
        WorkspaceBackupCodec.encode(snapshot), snapshot.keys);
    final restored = decoded[LessonReading.key]!.single;
    expect((restored['notes'] as List).single['archived'], true);
    expect(restored['textScale'], 1.2);
    expect(restored['lineHeight'], 2.0);
  });
}
