import 'bundle_report_contract.dart';

class BundleCycleReport {
  const BundleCycleReport._(
      this.runId,
      this.approval,
      this.started,
      this.finished,
      this.stage,
      this.status,
      this.fingerprint,
      this.bundleDigest,
      this.records,
      this.assets,
      this.bytes);
  static const maxBytes = 16384,
      stages = ['snapshot', 'media', 'primary', 'replica', 'complete'];
  final String runId, approval, stage, status;
  final DateTime started, finished;
  final String? fingerprint, bundleDigest;
  final int? records, assets, bytes;
  factory BundleCycleReport.parse(List<int> raw, String inst, String source) {
    final r = BundleReportContract.decode(raw, inst, source,
        maxBytes: maxBytes,
        scope: 'academic_media_bundle_cycle_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'runId',
          'approval',
          'startedAt',
          'finishedAt',
          'stage',
          'status',
          'fingerprint',
          'bundleDigest',
          'records',
          'assets',
          'bytes',
          'remoteWrites',
          'deleted'
        });
    if (!stages.contains(r['stage']) ||
        !const ['failed', 'verified'].contains(r['status'])) {
      throw const FormatException('report stage');
    }
    final stage = r['stage'] as String,
        status = r['status'] as String,
        index = stages.indexOf(stage),
        start = BundleReportContract.date(r['startedAt']),
        end = BundleReportContract.date(r['finishedAt']);
    if (end.isBefore(start) ||
        (status == 'verified') != (stage == 'complete')) {
      throw const FormatException('report stages');
    }
    if ((index == 0 && (r['fingerprint'] != null || r['records'] != null)) ||
        (index < 2 && r['assets'] != null) ||
        (index < 3 && (r['bundleDigest'] != null || r['bytes'] != null))) {
      throw const FormatException('unexpected stage result');
    }
    final records = index >= 1
            ? BundleReportContract.count(r['records'], 0, 6000)
            : null,
        assets = index >= 2
            ? BundleReportContract.count(r['assets'], 0, 1200)
            : null;
    if (assets != null && (records == null || assets > records)) {
      throw const FormatException('report counts');
    }
    return BundleCycleReport._(
        BundleReportContract.run(r['runId']),
        BundleReportContract.hash(r['approval']),
        start,
        end,
        stage,
        status,
        index >= 1 ? BundleReportContract.hash(r['fingerprint']) : null,
        index >= 3 ? BundleReportContract.hash(r['bundleDigest']) : null,
        records,
        assets,
        index >= 3
            ? BundleReportContract.count(r['bytes'], 1, 180 * 1024 * 1024)
            : null);
  }
}
