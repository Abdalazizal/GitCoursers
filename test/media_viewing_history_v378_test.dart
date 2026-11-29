import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/media_viewing_history.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final first = DateTime.utc(2026, 11, 15, 10);
  List<Map<String, dynamic>> sample() => MediaViewingHistory.record([],
      projectId: 'lecture-1',
      title: 'محاضرة اختبار',
      sourceName: 'lecture.mp4',
      sourceBytes: 12000,
      positionMs: 5500,
      durationMs: 120000,
      watchedDeltaMs: 4000,
      now: first);

  test('counts actual sampled playback at normal and double speeds', () {
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 1000,
            afterPositionMs: 2000,
            elapsedMs: 1000,
            speed: 1,
            continuouslyPlaying: true),
        1000);
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 2000,
            afterPositionMs: 4000,
            elapsedMs: 1000,
            speed: 2,
            continuouslyPlaying: true),
        1000);
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 1000,
            afterPositionMs: 1500,
            elapsedMs: 1000,
            speed: 0.5,
            continuouslyPlaying: true),
        1000);
  });

  test('never counts seeks, pauses, buffering or implausible clock gaps', () {
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 100,
            afterPositionMs: 55000,
            elapsedMs: 1000,
            speed: 1,
            continuouslyPlaying: true),
        0);
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 1000,
            afterPositionMs: 2000,
            elapsedMs: 1000,
            speed: 1,
            continuouslyPlaying: false),
        0);
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 2000,
            afterPositionMs: 1000,
            elapsedMs: 1000,
            speed: 1,
            continuouslyPlaying: true),
        0);
    expect(
        MediaViewingHistory.eligibleWatchedMs(
            beforePositionMs: 1000,
            afterPositionMs: 3000,
            elapsedMs: 60000,
            speed: 1,
            continuouslyPlaying: true),
        0);
  });

  test('replays increase observed time; position is not declared completion',
      () {
    final one = sample();
    final two = MediaViewingHistory.record(one,
        projectId: 'lecture-1',
        title: 'محاضرة اختبار',
        sourceName: 'lecture.mp4',
        sourceBytes: 12000,
        positionMs: 1500,
        durationMs: 120000,
        watchedDeltaMs: 1000,
        now: first.add(const Duration(minutes: 1)));
    expect(two, hasLength(1));
    expect(two.single['watchedMs'], 5000);
    expect(two.single['positionMs'], 1500);
    expect(one.single['positionMs'], 5500);
  });

  test('different source files under the same project never overwrite history',
      () {
    final one = sample();
    final next = MediaViewingHistory.record(one,
        projectId: 'lecture-1',
        title: 'محاضرة اختبار',
        sourceName: 'updated.mp4',
        sourceBytes: 13000,
        positionMs: 0,
        durationMs: 150000,
        watchedDeltaMs: 0);
    expect(next, hasLength(2));
    expect(next.first['watchedMs'], 4000);
    expect(next.last['watchedMs'], 0);
    expect(next.first['id'], isNot(next.last['id']));
  });

  test('invalid counts and forged identity are rejected before backup restore',
      () {
    final one = sample();
    final forged = [
      <String, dynamic>{...one.single, 'id': 'fake'}
    ];
    expect(MediaViewingHistory.validate(forged), isNotEmpty);
    expect(
        () => WorkspaceBackupCodec.decode(
            WorkspaceBackupCodec.encode({MediaViewingHistory.key: forged}),
            [MediaViewingHistory.key]),
        throwsFormatException);
    expect(
        () => MediaViewingHistory.record(one,
            projectId: 'lecture-1',
            title: 'محاضرة اختبار',
            sourceName: 'lecture.mp4',
            sourceBytes: 12000,
            positionMs: 120001,
            durationMs: 120000,
            watchedDeltaMs: 1000),
        throwsFormatException);
  });

  test('archive, restore, deletion do not mutate original records', () {
    final one = sample();
    final id = one.single['id'] as String;
    final archived = MediaViewingHistory.setArchived(one, id, true);
    expect(archived.single['archived'], true);
    expect(one.single['archived'], false);
    final restored = MediaViewingHistory.setArchived(archived, id, false);
    expect(restored.single['watchedMs'], 4000);
    expect(MediaViewingHistory.remove(restored, id), isEmpty);
    expect(one, hasLength(1));
  });

  test('valid journal survives portable backup roundtrip', () {
    final journal = sample();
    final backup =
        WorkspaceBackupCodec.encode({MediaViewingHistory.key: journal});
    final restored =
        WorkspaceBackupCodec.decode(backup, [MediaViewingHistory.key]);
    expect(restored[MediaViewingHistory.key]!.single['watchedMs'], 4000);
  });
}
