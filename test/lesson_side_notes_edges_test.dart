import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';

void main() {
  final original = DateTime.utc(2026, 11, 14, 9);
  final changed = DateTime.utc(2026, 11, 15, 9);
  final source = <String, dynamic>{
    'id': 'lesson-101',
    'body': 'الفقرة الأولى\n\nالفقرة الثانية',
    'updatedAt': original.toIso8601String(),
  };
  final base = LessonReading.checkpoint(source, 0, null,
      now: original, textScale: 1.2, lineHeight: 2.0);

  Map<String, dynamic> note(Map<String, dynamic> row,
          {String id = 'n-1',
          String text = 'خلاصة',
          String quote = 'الفقرة الأولى',
          int paragraph = 0}) =>
      LessonReading.addNote(row,
          noteId: id,
          text: text,
          quote: quote,
          paragraph: paragraph,
          sourceVersion: original.toIso8601String(),
          now: original);

  test(
      'the note text is trimmed; 20,000 characters are kept, 20,001 are refused',
      () {
    expect(note(base, text: '  خلاصة  ')['notes'].first['text'], 'خلاصة');
    expect(() => note(base, text: 'ع' * 20000), returnsNormally);
    expect(() => note(base, text: 'ع' * 20001), throwsFormatException);
  });

  test(
      'a quote of 20,001 characters is refused; a paragraph below zero is refused',
      () {
    expect(() => note(base, quote: 'ق' * 20001), throwsFormatException);
    expect(() => note(base, paragraph: -1), throwsFormatException);
  });

  test('a note id of 120 characters is kept; 121 is refused', () {
    expect(() => note(base, id: 'i' * 120), returnsNormally);
    expect(() => note(base, id: 'i' * 121), throwsFormatException);
  });

  test('text scale is accepted from 0.8 to 1.8 only', () {
    expect(
        LessonReading.validate([
          {...base, 'textScale': 0.8}
        ]),
        isEmpty);
    expect(
        LessonReading.validate([
          {...base, 'textScale': 1.8}
        ]),
        isEmpty);
    expect(
        LessonReading.validate([
          {...base, 'textScale': 0.79}
        ]),
        isNotEmpty);
    expect(
        LessonReading.validate([
          {...base, 'textScale': 1.81}
        ]),
        isNotEmpty);
  });

  test('line height is accepted from 1.4 to 2.2 only', () {
    expect(
        LessonReading.validate([
          {...base, 'lineHeight': 1.4}
        ]),
        isEmpty);
    expect(
        LessonReading.validate([
          {...base, 'lineHeight': 2.2}
        ]),
        isEmpty);
    expect(
        LessonReading.validate([
          {...base, 'lineHeight': 1.39}
        ]),
        isNotEmpty);
    expect(
        LessonReading.validate([
          {...base, 'lineHeight': 2.21}
        ]),
        isNotEmpty);
  });

  test('a change with neither text nor archive flag is an argument error', () {
    final row = note(base);
    expect(() => LessonReading.changeNote(row, 'n-1'), throwsArgumentError);
  });

  test('archiving keeps the learner text and the original quote', () {
    final row = note(base);
    final archived =
        LessonReading.changeNote(row, 'n-1', archived: true, now: changed);
    final saved = (archived['notes'] as List).first as Map;
    expect(saved['archived'], isTrue);
    expect(saved['text'], 'خلاصة');
    expect(saved['quote'], 'الفقرة الأولى');
    expect(saved['updatedAt'], '2026-11-15T09:00:00.000Z');
  });

  test('a revised text is trimmed and the original citation stays', () {
    final row = note(base);
    final revised =
        LessonReading.changeNote(row, 'n-1', text: '  جديد  ', now: changed);
    final saved = (revised['notes'] as List).first as Map;
    expect(saved['text'], 'جديد');
    expect(saved['sourceVersion'], original.toIso8601String());
    expect(saved['paragraph'], 0);
  });
}
