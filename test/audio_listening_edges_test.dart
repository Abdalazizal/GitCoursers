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
  test(
      'an unknown duration stores the position but gives no percent and no completion',
      () {
    final saved = AudioListening.savePosition(record(duration: 0),
        positionMs: 5000, durationMs: 0, now: now);
    expect(saved['positionMs'], 5000);
    expect(saved['percent'], 0);
    expect(saved['completedAt'], isNull);
  });

  test('a negative duration is treated as unknown', () {
    final saved = AudioListening.savePosition(record(),
        positionMs: 300, durationMs: -5, now: now);
    expect(saved['durationMs'], 0);
    expect(saved['positionMs'], 300);
  });

  test(
      'reaching the exact end records completion; a position past the end is clamped to it',
      () {
    final done = AudioListening.savePosition(record(),
        positionMs: 120000, durationMs: 120000, now: now);
    expect(done['completedAt'], '2026-11-16T09:00:00.000Z');
    expect(done['percent'], 100);
    final past = AudioListening.savePosition(record(),
        positionMs: 999999, durationMs: 120000, now: now);
    expect(past['positionMs'], 120000);
    expect(past['completedAt'], '2026-11-16T09:00:00.000Z');
  });

  test(
      'a replay before the end keeps the first completion time and moves updatedAt',
      () {
    final first = AudioListening.savePosition(record(),
        positionMs: 120000, durationMs: 120000, now: now);
    final replay = AudioListening.savePosition(first,
        positionMs: 50000, durationMs: 120000, now: later);
    expect(replay['completedAt'], '2026-11-16T09:00:00.000Z');
    expect(replay['updatedAt'], '2026-11-16T10:00:00.000Z');
  });

  test('only the presets are accepted as speed', () {
    expect(AudioListening.setSpeed(record(), 1.25, now: now)['speed'], 1.25);
    expect(AudioListening.setSpeed(record(), 2.0, now: now)['speed'], 2.0);
    expect(() => AudioListening.setSpeed(record(), 1.1, now: now),
        throwsFormatException);
    expect(() => AudioListening.setSpeed(record(), 0.5, now: now),
        throwsFormatException);
  });

  test(
      'a blank bookmark label becomes the default; a bookmark past the end is clamped',
      () {
    final marked = AudioListening.addBookmark(record(),
        positionMs: 130000, label: '   ', now: now);
    final bookmark =
        (marked['bookmarks'] as List).first as Map<String, dynamic>;
    expect(bookmark['positionMs'], 120000);
    expect(bookmark['label'], 'علامة');
  });

  test('a label of 80 characters is kept; 81 is refused', () {
    expect(
        () => AudioListening.addBookmark(record(),
            positionMs: 1, label: 'ع' * 80, now: now),
        returnsNormally);
    expect(
        () => AudioListening.addBookmark(record(),
            positionMs: 1, label: 'ع' * 81, now: now),
        throwsFormatException);
  });

  test('bookmarks stay sorted by position; the fifty-first is refused', () {
    final two = AudioListening.addBookmark(
        AudioListening.addBookmark(record(),
            positionMs: 5000, label: 'ب', now: now),
        positionMs: 1000,
        label: 'أ',
        now: now);
    expect([for (final b in two['bookmarks'] as List) (b as Map)['positionMs']],
        [1000, 5000]);

    var full = record();
    for (var i = 0; i < AudioListening.maxBookmarks; i++) {
      full =
          AudioListening.addBookmark(full, positionMs: i, label: 'x', now: now);
    }
    expect(
        () => AudioListening.addBookmark(full,
            positionMs: 60, label: 'x', now: now),
        throwsFormatException);
  });

  test(
      'with an unknown duration a bookmark keeps its position; removing a missing one is refused',
      () {
    final marked = AudioListening.addBookmark(record(duration: 0),
        positionMs: 90000, label: 'x', now: now);
    expect(((marked['bookmarks'] as List).first as Map)['positionMs'], 90000);
    expect(
        () => AudioListening.removeBookmark(marked, -1), throwsFormatException);
    expect(
        () => AudioListening.removeBookmark(marked, 1), throwsFormatException);
  });

  test(
      'the extension decides support, ignoring case; a name without an extension is refused',
      () {
    expect(AudioListening.unsupportedMessage('Song.MP3'), isNull);
    expect(AudioListening.unsupportedMessage('a.b.m4a'), isNull);
    expect(AudioListening.unsupportedMessage('Lecture.FLAC'), isNotNull);
    expect(AudioListening.unsupportedMessage('readme'), isNotNull);
  });

  test(
      'at the record limit a new key is refused, but replacing an existing key is allowed',
      () {
    final full = [
      for (var i = 0; i < AudioListening.maxRecords; i++) {'key': 'k$i'}
    ];
    expect(() => AudioListening.upsert(full, {'key': 'new'}),
        throwsFormatException);
    final replaced = AudioListening.upsert(full, {'key': 'k0', 'v': 1});
    expect(replaced.length, AudioListening.maxRecords);
    expect(replaced.last['v'], 1);
  });

  test('a record needs a lesson and a source reference that are not blank', () {
    expect(
        () => AudioListening.newRecord(
            lessonId: ' ',
            sourceRef: 'a.mp3',
            contentType: 'audio/mpeg',
            now: now),
        throwsFormatException);
    expect(
        () => AudioListening.newRecord(
            lessonId: 'L1',
            sourceRef: '   ',
            contentType: 'audio/mpeg',
            now: now),
        throwsFormatException);
  });
}
