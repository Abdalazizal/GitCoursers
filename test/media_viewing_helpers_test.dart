import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/media_viewing_history.dart';

void main() {
  final rows = <Map<String, dynamic>>[
    {
      'id': 'r1',
      'title': 'محاضرة الشبكات',
      'sourceName': 'lec1.mp4',
      'archived': false,
      'watchedMs': 4000
    },
    {
      'id': 'r2',
      'title': 'Networks',
      'sourceName': 'old.mp4',
      'archived': true,
      'watchedMs': 9000
    },
    {
      'id': 'r3',
      'title': 'Algebra',
      'sourceName': 'NETS.mp3',
      'archived': false,
      'watchedMs': 6000
    },
  ];

  test('the list shows the rows of the chosen archive state', () {
    expect([
      for (final r in MediaViewingHistory.filterRows(rows, archived: false))
        r['id']
    ], [
      'r1',
      'r3'
    ]);
    expect([
      for (final r in MediaViewingHistory.filterRows(rows, archived: true))
        r['id']
    ], [
      'r2'
    ]);
  });

  test(
      'the search is trimmed, ignores letter case and checks the source name too',
      () {
    expect([
      for (final r in MediaViewingHistory.filterRows(rows,
          archived: false, query: 'nets'))
        r['id']
    ], [
      'r3'
    ]);
    expect([
      for (final r in MediaViewingHistory.filterRows(rows,
          archived: true, query: '  NETWORKS  '))
        r['id']
    ], [
      'r2'
    ]);
    expect([
      for (final r in MediaViewingHistory.filterRows(rows,
          archived: false, query: '   '))
        r['id']
    ], [
      'r1',
      'r3'
    ]);
  });

  test('the total counts live rows only', () {
    expect(MediaViewingHistory.liveWatchedMs(rows), 10000);
    expect(MediaViewingHistory.liveWatchedMs([]), 0);
  });

  test('durations read as minutes and seconds; hours appear from one hour up',
      () {
    expect(MediaViewingHistory.formatDuration(0), '0 د 0 ث');
    expect(MediaViewingHistory.formatDuration(65000), '1 د 5 ث');
    expect(MediaViewingHistory.formatDuration(59999), '0 د 59 ث');
    expect(MediaViewingHistory.formatDuration(3725000), '1 س 2 د 5 ث');
  });
}
