import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_pdf_notes.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_hall_journal_cloud.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_hall_assets_cloud.dart';

void main() {
  const version = '2026-11-22T00:00:00.000Z';
  final now = DateTime.utc(2026, 11, 22);
  test('PDF identity rejects invalid signatures and hashes', () {
    expect(
        () => LearningHallPdfNotes.fingerprint(Uint8List.fromList([1, 2, 3])),
        throwsFormatException);
    final pdf = Uint8List.fromList('%PDF-demo'.codeUnits);
    final digest = LearningHallPdfNotes.fingerprint(pdf);
    expect(digest.length, 64);
    expect(() => LearningHallPdfNotes.identity('lesson', 'fake'),
        throwsFormatException);
  });
  test('PDF chapter position, bookmarks and notes do not alter lesson status',
      () {
    final row = LearningHallPdfNotes.create(
        lessonId: 'l1',
        digest: List.filled(64, 'a').join(),
        fileName: 'book.pdf',
        sourceVersion: version,
        now: now);
    final moved = LearningHallPdfNotes.move(row, 4, 20, now: now);
    final marked = LearningHallPdfNotes.mark(moved, 4, now: now);
    final annotated = LearningHallPdfNotes.note(marked,
        page: 4, text: 'نقطة تعليمية', now: now);
    expect(annotated['pageIndex'], 4);
    expect((annotated['bookmarks'] as List).length, 1);
    expect((annotated['notes'] as List).length, 1);
    expect(annotated.containsKey('completedAt'), false);
    expect(LearningHallPdfNotes.validate([annotated]), isEmpty);
    final unmarked = LearningHallPdfNotes.mark(annotated, 4, now: now);
    expect((unmarked['bookmarks'] as List), isEmpty);
  });
  test('PDF annotations are source bound and fail on duplicates', () {
    final row = LearningHallPdfNotes.create(
        lessonId: 'l1',
        digest: List.filled(64, 'b').join(),
        fileName: 'book.pdf',
        sourceVersion: version,
        now: now);
    // Stored duplicates are reported; upsert replaces by id so it can never
    // produce a duplicate (it heals a duplicated list into a single row).
    expect(LearningHallPdfNotes.validate([row, row]), isNotEmpty);
    expect(LearningHallPdfNotes.upsert([row, row], row), [row]);
    expect(LearningHallPdfNotes.upsert([row], row), hasLength(1));
    expect(() => LearningHallPdfNotes.move(row, 20, 20), throwsFormatException);
    expect(() => LearningHallPdfNotes.note(row, page: 1, text: 'x'),
        throwsFormatException);
  });
  test('institutional file list and ephemeral signed URL are checked', () {
    final row = {
      'recordId': 'fileOne',
      'filename': 'chapter.pdf',
      'sizeBytes': 128,
      'sha256': List.filled(64, 'a').join(),
      'mimeType': 'application/pdf',
      'status': 'published'
    };
    final page = {
      'scope': AcademyLearningHallAssetsCloud.scope,
      'items': [row],
      'hasMore': false,
      'nextCursor': null
    };
    expect(AcademyLearningHallAssetsCloud.parseList(page), isNotNull);
    expect(
        AcademyLearningHallAssetsCloud.parseList({
          ...page,
          'items': [
            {...row, 'url': 'https://example.org/secret'}
          ]
        }),
        isNull);
    expect(
        AcademyLearningHallAssetsCloud.downloadUrl({
          'scope': 'short_lived_verified_asset_download',
          'expiresInSeconds': 60,
          'url': 'https://storage.googleapis.com/example?X-Goog-Signature=test'
        }),
        isNotNull);
    expect(
        AcademyLearningHallAssetsCloud.downloadUrl({
          'scope': 'short_lived_verified_asset_download',
          'expiresInSeconds': 60,
          'url': 'https://evil.example.org/asset'
        }),
        isNull);
  });
  test('cloud study contract refuses arbitrary grade/invalid payload', () {
    const kind = 'reading';
    final source = AcademyLearningHallJournalCloud.sourceHash('l1', kind);
    final record = {
      'scope': AcademyLearningHallJournalCloud.scope,
      'revision': 1,
      'sourceChanged': false,
      'item': {
        'mediaKind': kind,
        'sourceHash': source,
        'note': 'ملاحظة',
        'positionMs': 0,
        'durationMs': 0,
        'page': 0,
        'anchors': [],
        'updatedAt': version
      }
    };
    expect(
        AcademyLearningHallJournalCloud.parse(record,
            kind: kind, source: source),
        isNotNull);
    expect(
        AcademyLearningHallJournalCloud.parse(
            {...record, 'scope': 'official_grade'},
            kind: kind, source: source),
        isNull);
    expect(
        AcademyLearningHallJournalCloud.parse({
          ...record,
          'item': {
            ...(record['item'] as Map<String, dynamic>),
            'positionMs': -4
          }
        }, kind: kind, source: source),
        isNull);
  });
}
// The strict signed-URL parser refuses credentials, untrusted hosts and
// publication URLs without the expected scope/expiry.
