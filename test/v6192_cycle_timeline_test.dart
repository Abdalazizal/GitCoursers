import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_cycle/cycle_timeline.dart';
import 'package:smart_horizons_academy/core/administration/recovery_cycle/cycle_timeline_csv.dart';
import 'v6192_recovery_cycle_report_test.dart' show fixture;

List<int> bytes(Map<String, dynamic> m) => utf8.encode(jsonEncode(m));
void main() {
  test('deduplicates exact repeated reports and sorts by start time', () {
    final a = fixture(),
        b = fixture()
          ..addAll({
            'runId': '12345678-abcd-4abc-8abc-123456789abd',
            'startedAt': '2026-06-02T12:00:00.000Z',
            'finishedAt': '2026-06-02T12:01:00.000Z'
          });
    final t = RecoveryCycleTimeline.parse(
        [bytes(a), bytes(b), bytes(a)], 'school', 'source-project');
    expect(t.rows.length, 2);
    expect(t.rows.first.runId, b['runId']);
    expect(t.count('review_required'), 2);
    expect(t.filter('all', '2026-06-02').length, 1);
    expect(RecoveryCycleTimelineCsv.encode(t.rows),
        contains('primary_only_files'));
  });
  test('conflicting duplicate run ID and mismatched scopes are rejected', () {
    final a = fixture(),
        b = fixture()..['finishedAt'] = '2026-06-01T12:02:00.000Z';
    expect(
        () => RecoveryCycleTimeline.parse(
            [bytes(a), bytes(b)], 'school', 'source-project'),
        throwsFormatException);
    expect(
        () =>
            RecoveryCycleTimeline.parse([bytes(a)], 'other', 'source-project'),
        throwsFormatException);
  });
}
