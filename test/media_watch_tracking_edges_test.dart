import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/media_viewing_history.dart';

final now = DateTime.utc(2026, 11, 15, 10);

List<Map<String, dynamic>> journal(
        {int positionMs = 5500,
        int durationMs = 120000,
        int watchedDeltaMs = 4000,
        String title = 'محاضرة'}) =>
    MediaViewingHistory.record([],
        projectId: 'lecture-1',
        title: title,
        sourceName: 'lecture.mp4',
        sourceBytes: 12000,
        positionMs: positionMs,
        durationMs: durationMs,
        watchedDeltaMs: watchedDeltaMs,
        now: now);

Map<String, dynamic> first(
        List<Map<String, dynamic>> rows, Map<String, dynamic> change) =>
    {...rows.first, ...change};

void main() {
  test('a valid journal has no issues', () {
    expect(MediaViewingHistory.validate(journal()), isEmpty);
  });

  test('a position past the duration, or a zero duration, is an invalid record',
      () {
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'positionMs': 120001})
        ]),
        ['سجل مشاهدة غير صالح']);
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'durationMs': 0})
        ]),
        ['سجل مشاهدة غير صالح']);
  });

  test('watched time of 1000 hours is the upper bound', () {
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'watchedMs': 3600000000})
        ]),
        isEmpty);
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'watchedMs': 3600000001})
        ]),
        ['سجل مشاهدة غير صالح']);
  });

  test(
      'a title of 180 characters is kept; 181 or a blank title is an invalid record',
      () {
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'title': 'ع' * 180})
        ]),
        isEmpty);
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'title': 'ع' * 181})
        ]),
        ['سجل مشاهدة غير صالح']);
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'title': '  '})
        ]),
        ['سجل مشاهدة غير صالح']);
  });

  test('a changed file size no longer matches the record identity', () {
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'sourceBytes': 12001})
        ]),
        ['هوية مصدر المشاهدة لا تطابق السجل']);
    expect(
        MediaViewingHistory.validate([
          first(journal(), {'sourceBytes': 0})
        ]),
        ['بيانات مصدر المشاهدة غير صالحة']);
  });

  test(
      'a single session credit of 2 minutes is accepted; more than that is refused',
      () {
    expect(journal(watchedDeltaMs: 120000).single['watchedMs'], 120000);
    expect(() => journal(watchedDeltaMs: 120001), throwsFormatException);
  });

  test('watched time adds up across sessions of the same file', () {
    final once = journal(watchedDeltaMs: 4000);
    final again = MediaViewingHistory.record(once,
        projectId: 'lecture-1',
        title: 'محاضرة',
        sourceName: 'lecture.mp4',
        sourceBytes: 12000,
        positionMs: 9000,
        durationMs: 120000,
        watchedDeltaMs: 6000,
        now: now);
    expect(again.length, 1);
    expect(again.single['watchedMs'], 10000);
  });

  test('a position at the very end is accepted; past it is refused', () {
    expect(journal(positionMs: 120000).single['positionMs'], 120000);
    expect(() => journal(positionMs: 120001), throwsFormatException);
  });

  test(
      'archiving and removing an existing record; a missing one is a state error',
      () {
    final rows = journal();
    final archived = MediaViewingHistory.setArchived(
        rows, rows.single['id'] as String, true);
    expect(archived.single['archived'], isTrue);
    expect(rows.single['archived'], isFalse);
    expect(
        MediaViewingHistory.remove(rows, rows.single['id'] as String), isEmpty);
    expect(() => MediaViewingHistory.setArchived(rows, 'ghost', true),
        throwsStateError);
    expect(() => MediaViewingHistory.remove(rows, 'ghost'), throwsStateError);
  });

  test('archiving or removing refuses a journal that is already invalid', () {
    final broken = [
      first(journal(), {'durationMs': 0})
    ];
    expect(
        () => MediaViewingHistory.setArchived(
            broken, broken.single['id'] as String, true),
        throwsFormatException);
    expect(
        () => MediaViewingHistory.remove(broken, broken.single['id'] as String),
        throwsFormatException);
  });
}
