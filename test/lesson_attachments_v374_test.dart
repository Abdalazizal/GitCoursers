import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_attachments.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);
  final published = <String, dynamic>{
    'id': 'lesson',
    'type': 'lesson',
    'status': 'published',
    'archived': false,
    'updatedAt': now.toIso8601String(),
  };

  test('text attachment has stable source and survives local backup roundtrip',
      () {
    final bytes = Uint8List.fromList(utf8.encode('نص مرفق للتعلم'));
    final doc = LessonAttachments.create(
        id: 'a1',
        lesson: published,
        fileName: '/unsafe/folder/notes.txt',
        data: bytes,
        now: now);
    expect(doc['fileName'], 'notes.txt');
    expect(doc['sourceVersion'], now.toIso8601String());
    expect(LessonAttachments.validate([doc]), isEmpty);
    expect(LessonAttachments.contents(doc), bytes);
    final backup = WorkspaceBackupCodec.encode({
      LessonAttachments.key: [doc]
    }, exportedAt: now);
    final decoded =
        WorkspaceBackupCodec.decode(backup, [LessonAttachments.key]);
    expect(decoded[LessonAttachments.key]!.single['id'], 'a1');
  });

  test('rejects spoofed PDF and any extension outside allowlist', () {
    final bytes =
        Uint8List.fromList(utf8.encode('Plain text pretending to be a PDF'));
    expect(
        () => LessonAttachments.create(
            id: 'badpdf',
            lesson: published,
            fileName: 'doc.pdf',
            data: bytes,
            now: now),
        throwsFormatException);
    expect(
        () => LessonAttachments.create(
            id: 'badexe',
            lesson: published,
            fileName: 'program.exe',
            data: bytes,
            now: now),
        throwsFormatException);
  });

  test('rejects data tampering and duplicate identities before restore', () {
    final bytes = Uint8List.fromList(utf8.encode('ملف محلي'));
    final doc = LessonAttachments.create(
        id: 'unique',
        lesson: published,
        fileName: 'readme.md',
        data: bytes,
        now: now);
    expect(
        LessonAttachments.validate([
          doc,
          {...doc}
        ]),
        isNotEmpty);
    expect(
        LessonAttachments.validate([
          {...doc, 'bytes': 4}
        ]),
        isNotEmpty);
    expect(
        LessonAttachments.validate([
          {...doc, 'encoded': 'not base64'}
        ]),
        isNotEmpty);
  });

  test('draft and archived lessons cannot receive new attachments', () {
    final bytes = Uint8List.fromList(utf8.encode('local'));
    expect(
        () => LessonAttachments.create(
            id: 'a',
            lesson: {
              ...published,
              'status': 'draft',
            },
            fileName: 'readme.txt',
            data: bytes),
        throwsStateError);
    expect(
        () => LessonAttachments.create(
            id: 'b',
            lesson: {
              ...published,
              'archived': true,
            },
            fileName: 'readme.txt',
            data: bytes),
        throwsStateError);
  });
}
