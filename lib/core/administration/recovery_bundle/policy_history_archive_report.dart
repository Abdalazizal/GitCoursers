import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';

class PolicyHistoryArchiveReport {
  static const maxBytes = 16 * 1024;
  static const heads = {
    'catalog',
    'share',
    'participation',
    'assistant',
    'calendarPush',
    'recommendations'
  };
  static const sections = {
    ...heads,
    'catalogHistory',
    'shareHistory',
    'participationHistory',
    'assistantHistory',
    'recommendationHistory',
    'policyBackups',
    'recognitionBackups'
  };
  final Map<String, int> counts;
  final int records, encodedBytes;
  final String fingerprint, planDigest;
  final DateTime checkedAt;
  const PolicyHistoryArchiveReport._(this.counts, this.records,
      this.encodedBytes, this.fingerprint, this.planDigest, this.checkedAt);
  factory PolicyHistoryArchiveReport.parse(
      List<int> bytes, String institution, String project) {
    final r = BundleReportContract.decode(bytes, institution, project,
        maxBytes: maxBytes,
        scope: 'institution_policy_history_archive_report_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'counts',
          'records',
          'encodedBytes',
          'fingerprint',
          'checkedAt',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    final c = r['counts'];
    if (c is! Map || !BundleReportContract.exact(c, sections)) {
      throw const FormatException('Policy archive sections');
    }
    final counts = {
      for (final key in sections)
        key: BundleReportContract.count(
            c[key], 0, heads.contains(key) ? 1 : 1200)
    };
    final records = BundleReportContract.count(r['records'], 0, 6000),
        size =
            BundleReportContract.count(r['encodedBytes'], 0, 32 * 1024 * 1024);
    if (counts.values.fold<int>(0, (a, b) => a + b) != records ||
        (records == 0) != (size == 0)) {
      throw const FormatException('Policy archive totals');
    }
    return PolicyHistoryArchiveReport._(
        Map.unmodifiable(counts),
        records,
        size,
        BundleReportContract.hash(r['fingerprint']),
        BundlePlanDigest.verify(r),
        BundleReportContract.date(r['checkedAt']));
  }
}
