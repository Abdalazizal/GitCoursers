import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/audio_listening.dart';

final now = DateTime.utc(2026, 11, 16, 9);
final later = DateTime.utc(2026, 11, 16, 10);

Map<String, dynamic> record({int duration = 120000}) => {
      ...AudioListening.newRecord(
          lessonId: 'L1',
          sourceRef: 'lecture.mp3',
          contentType: 'audio/mpeg',
          now: now),
      'durationMs': duration,
    };

void main() {
  test('lifecycle: allowed moves pass, skipped moves are refused', () {
    expect(AudioListening.change('unloaded', 'ready'), 'ready');
    expect(AudioListening.change('completed', 'playing'), 'playing');
    expect(AudioListening.change('paused', 'unloaded'),
        'unloaded'); // choosing another file
    expect(
        () => AudioListening.change('unloaded', 'playing'), throwsStateError);
    expect(() => AudioListening.change('x', 'ready'), throwsStateError);
    expect(
        () => AudioListening.change('ready', 'bogus'), throwsFormatException);
  });

  test('supported formats are case-insensitive; others get a clear message',
      () {
    expect(AudioListening.unsupportedMessage('lecture.MP3'), isNull);
    expect(AudioListening.unsupportedMessage('lecture.flac'),
        contains('الترميز غير مدعوم'));
    expect(AudioListening.unsupportedMessage('noextension'), isNotNull);
  });

  test(
      'position is clamped to the duration; an unknown duration does not clamp',
      () {
    expect(AudioListening.clampPosition(-5, 100), 0);
    expect(AudioListening.clampPosition(150, 100), 100);
    expect(AudioListening.clampPosition(50, 0), 50);
  });

  test('percent is floored, 0 to 100, and 0 with unknown duration', () {
    expect(AudioListening.percent(30000, 120000), 25); // 30000 × 100 ÷ 120000
    expect(AudioListening.percent(1, 3), 33);
    expect(AudioListening.percent(5, 0), 0);
    expect(AudioListening.percent(200, 100), 100);
  });

  test('a new record is keyed by lesson and file, and needs both', () {
    expect(record()['key'], 'L1|lecture.mp3');
    expect(
        () => AudioListening.newRecord(
            lessonId: ' ',
            sourceRef: 'a.mp3',
            contentType: 'audio/mpeg',
            now: now),
        throwsFormatException);
    expect(
        () => AudioListening.newRecord(
            lessonId: 'L1', sourceRef: '', contentType: 'audio/mpeg', now: now),
        throwsFormatException);
  });

  test(
      'saving the position records completion only when the end is reached, and keeps the first completion time',
      () {
    final mid = AudioListening.savePosition(record(),
        positionMs: 60000, durationMs: 120000, now: now);
    expect(mid['percent'], 50);
    expect(mid['completedAt'], isNull);

    final end = AudioListening.savePosition(mid,
        positionMs: 150000, durationMs: 120000, now: now);
    expect(end['positionMs'], 120000);
    expect(end['percent'], 100);
    expect(end['completedAt'], now.toIso8601String());

    final again = AudioListening.savePosition(end,
        positionMs: 60000, durationMs: 120000, now: later);
    expect(again['completedAt'], now.toIso8601String());
  });

  test('speed must be one of the presets', () {
    expect(AudioListening.setSpeed(record(), 1.25, now: now)['speed'], 1.25);
    expect(() => AudioListening.setSpeed(record(), 1.1, now: now),
        throwsFormatException);
  });

  test('bookmarks are clamped, sorted, labelled by default, and removable', () {
    var r = AudioListening.addBookmark(record(),
        positionMs: 40000, label: '', now: now);
    r = AudioListening.addBookmark(r,
        positionMs: 200000, label: 'النهاية', now: now);
    final marks = r['bookmarks'] as List;
    expect(
        marks.map((m) => (m as Map)['positionMs']).toList(), [40000, 120000]);
    expect((marks.first as Map)['label'], 'علامة');
    expect(
        AudioListening.removeBookmark(r, 0)['bookmarks'] as List, hasLength(1));
    expect(() => AudioListening.removeBookmark(r, 5), throwsFormatException);
  });

  test('a valid record has no issues; broken ones are reported', () {
    expect(AudioListening.validate(record()), isEmpty);
    expect(AudioListening.validate({...record(), 'key': 'other'}), isNotEmpty);
    expect(AudioListening.validate({...record(), 'positionMs': 130000}),
        isNotEmpty);
    expect(AudioListening.validate({...record(), 'speed': 1.1}), isNotEmpty);
  });

  test('upsert replaces a record with the same key instead of duplicating it',
      () {
    final first = record();
    final list = AudioListening.upsert([], first);
    final moved = AudioListening.savePosition(first,
        positionMs: 1000, durationMs: 120000, now: later);
    final replaced = AudioListening.upsert(list, moved);
    expect(replaced, hasLength(1));
    expect(replaced.single['positionMs'], 1000);
  });
}
