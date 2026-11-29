import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_attachments.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);
  final published = <String, dynamic>{
    'id': 'lesson',
    'type': 'lesson',
    'status': 'published',
    'archived': false,
    'updatedAt': now.toIso8601String(),
  };
  Uint8List text(String s) => Uint8List.fromList(utf8.encode(s));

  test('a Windows path keeps only the file name; a file name is trimmed', () {
    expect(LessonAttachments.safeName('C:\\files\\a.txt'), 'a.txt');
    expect(LessonAttachments.safeName('  b.md  '), 'b.md');
  });

  test('empty, dot, control-character and folder-only names are refused', () {
    expect(() => LessonAttachments.safeName('   '), throwsFormatException);
    expect(() => LessonAttachments.safeName('.'), throwsFormatException);
    expect(() => LessonAttachments.safeName('..'), throwsFormatException);
    expect(
        () => LessonAttachments.safeName('a\u0001.txt'), throwsFormatException);
    expect(() => LessonAttachments.safeName('folder/'), throwsFormatException);
  });

  test('a name of 120 characters is kept; 121 is refused', () {
    expect(LessonAttachments.safeName('a' * 116 + '.txt').length, 120);
    expect(() => LessonAttachments.safeName('a' * 117 + '.txt'),
        throwsFormatException);
  });

  test('extensions are compared in lower case; a name without one is refused',
      () {
    expect(LessonAttachments.extension('Notes.TXT'), 'txt');
    expect(LessonAttachments.extension('scan.JPEG'), 'jpeg');
    expect(() => LessonAttachments.extension('readme'), throwsFormatException);
  });

  test('a PDF needs its header; PNG needs all eight signature bytes', () {
    expect(LessonAttachments.matchingContent('pdf', text('%PDF-1.4')), isTrue);
    expect(LessonAttachments.matchingContent('pdf', text('%PDF')), isFalse);
    final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
    expect(LessonAttachments.matchingContent('png', png), isTrue);
    expect(
        LessonAttachments.matchingContent('png', png.sublist(0, 7)), isFalse);
  });

  test(
      'a JPEG needs its three leading bytes; text with a NUL or invalid UTF-8 is refused',
      () {
    expect(
        LessonAttachments.matchingContent(
            'jpg', Uint8List.fromList([0xff, 0xd8, 0xff])),
        isTrue);
    expect(
        LessonAttachments.matchingContent(
            'jpg', Uint8List.fromList([0xff, 0xd8])),
        isFalse);
    expect(LessonAttachments.matchingContent('txt', text('a\u0000b')), isFalse);
    expect(
        LessonAttachments.matchingContent(
            'md', Uint8List.fromList([0xff, 0xfe])),
        isFalse);
    expect(LessonAttachments.matchingContent('txt', Uint8List(0)), isFalse);
  });

  test('a lesson that is not a lesson is refused with a state error', () {
    expect(
        () => LessonAttachments.create(
            id: 'a',
            lesson: {...published, 'type': 'unit'},
            fileName: 'a.txt',
            data: text('x'),
            now: now),
        throwsStateError);
  });

  test('2 MB is accepted; one byte more, or empty data, is refused', () {
    final exact =
        Uint8List.fromList(List.filled(LessonAttachments.maxSingleBytes, 0x61));
    expect(
        LessonAttachments.create(
            id: 'big',
            lesson: published,
            fileName: 'big.txt',
            data: exact,
            now: now)['bytes'],
        LessonAttachments.maxSingleBytes);
    final over = Uint8List.fromList(
        List.filled(LessonAttachments.maxSingleBytes + 1, 0x61));
    expect(
        () => LessonAttachments.create(
            id: 'over',
            lesson: published,
            fileName: 'over.txt',
            data: over,
            now: now),
        throwsFormatException);
    expect(
        () => LessonAttachments.create(
            id: 'none',
            lesson: published,
            fileName: 'none.txt',
            data: Uint8List(0),
            now: now),
        throwsFormatException);
  });

  test('the source version is copied from the lesson update time', () {
    final row = LessonAttachments.create(
        id: 'v',
        lesson: published,
        fileName: 'v.txt',
        data: text('x'),
        now: now);
    expect(row['sourceVersion'], '2026-11-15T00:00:00.000Z');
    expect(row['extension'], 'txt');
  });

  test('more than 100 attachments are refused as one message', () {
    final row = LessonAttachments.create(
        id: 'r',
        lesson: published,
        fileName: 'r.txt',
        data: text('x'),
        now: now);
    final many = [
      for (var i = 0; i <= LessonAttachments.maxRecords; i++)
        {...row, 'id': 'r$i'}
    ];
    expect(LessonAttachments.validate(many),
        ['عدد المرفقات أكبر من الحد المسموح']);
  });

  test('ten 2 MB attachments fit the 20 MB total; an eleventh is refused', () {
    final big = LessonAttachments.create(
        id: 'b',
        lesson: published,
        fileName: 'b.txt',
        data: Uint8List.fromList(
            List.filled(LessonAttachments.maxSingleBytes, 0x61)),
        now: now);
    final ten = [
      for (var i = 0; i < 10; i++) {...big, 'id': 'b$i'}
    ];
    expect(LessonAttachments.validate(ten), isEmpty);
    final eleven = [
      ...ten,
      {...big, 'id': 'b10'}
    ];
    expect(LessonAttachments.validate(eleven),
        ['سعة المرفقات المحلية تجاوزت 20 ميجابايت']);
  });

  test('a lesson lists only its own attachments in the chosen archive state',
      () {
    final records = <Map<String, dynamic>>[
      {'id': 'a1', 'lessonId': 'x', 'archived': false},
      {'id': 'a2', 'lessonId': 'x', 'archived': true},
      {'id': 'b1', 'lessonId': 'y', 'archived': false},
    ];
    expect([for (final r in LessonAttachments.forLesson(records, 'x')) r['id']],
        ['a1']);
    expect([
      for (final r in LessonAttachments.forLesson(records, 'x', archived: true))
        r['id']
    ], [
      'a2'
    ]);
    expect(LessonAttachments.forLesson(records, 'z'), isEmpty);
  });
}
