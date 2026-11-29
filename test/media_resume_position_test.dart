import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/media_viewing_history.dart';

List<Map<String, dynamic>> saved(int positionMs, {int durationMs = 120000}) =>
    MediaViewingHistory.record([],
        projectId: 'lecture-1',
        title: 'محاضرة',
        sourceName: 'lecture.mp4',
        sourceBytes: 12000,
        positionMs: positionMs,
        durationMs: durationMs,
        watchedDeltaMs: 0,
        now: DateTime.utc(2026, 11, 1));

int resume(List<Map<String, dynamic>> rows,
        {String source = 'lecture.mp4', int bytes = 12000}) =>
    MediaViewingHistory.resumePositionMs(rows,
        projectId: 'lecture-1', sourceName: source, sourceBytes: bytes);

void main() {
  test('a saved position in the middle of the file is resumed exactly', () {
    expect(resume(saved(60000)), 60000);
  });

  test('under 5 seconds starts from the beginning; exactly 5 seconds resumes',
      () {
    expect(resume(saved(4999)), 0);
    expect(resume(saved(5000)), 5000);
  });

  test(
      'within the last 10 seconds counts as finished and starts from the beginning',
      () {
    expect(resume(saved(109999)), 109999);
    expect(resume(saved(110000)), 0);
  });

  test(
      'a missing record, another file or an invalid identity starts from the beginning',
      () {
    expect(resume([]), 0);
    expect(resume(saved(60000), source: 'other.mp4'), 0);
    expect(resume(saved(60000), bytes: 12001), 0);
    expect(resume(saved(60000), bytes: 0), 0);
  });

  test('an archived record and a duplicated record do not resume', () {
    final rows = saved(60000);
    expect(
        resume([
          {...rows.first, 'archived': true}
        ]),
        0);
    expect(resume([...rows, ...rows]), 0);
  });
}
