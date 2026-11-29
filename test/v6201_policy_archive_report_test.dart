import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/policy_history_archive_report.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_plan_digest.dart';

Map<String, dynamic> report() => {
      'scope': 'institution_policy_history_archive_report_v1',
      'institutionId': 'academy',
      'sourceProject': 'shca-source',
      'counts': {
        for (final k in PolicyHistoryArchiveReport.sections)
          k: k == 'catalog' ? 1 : 0
      },
      'records': 1,
      'encodedBytes': 120,
      'fingerprint': 'a' * 64,
      'checkedAt': '2026-01-01T00:00:00.000Z',
      'remoteWrites': 0,
      'deleted': 0
    };
List<int> pack(Map<String, dynamic> r) => utf8.encode(jsonEncode({
      ...r,
      'planDigest':
          sha256.convert(utf8.encode(BundlePlanDigest.canonical(r))).toString()
    }));
void main() {
  test('valid scope and counts', () {
    final r = PolicyHistoryArchiveReport.parse(
        pack(report()), 'academy', 'shca-source');
    expect(r.records, 1);
    expect(r.counts.length, 13);
  });
  test('reject mismatched totals even with recomputed digest', () {
    expect(
        () => PolicyHistoryArchiveReport.parse(
            pack(report()..['records'] = 2), 'academy', 'shca-source'),
        throwsFormatException);
  });
  test('reject foreign project', () {
    expect(
        () => PolicyHistoryArchiveReport.parse(
            pack(report()), 'academy', 'other-project'),
        throwsFormatException);
  });
  test('reject tampered report', () {
    final raw = jsonDecode(utf8.decode(pack(report()))) as Map;
    raw['encodedBytes'] = 121;
    expect(
        () => PolicyHistoryArchiveReport.parse(
            utf8.encode(jsonEncode(raw)), 'academy', 'shca-source'),
        throwsFormatException);
  });
}
