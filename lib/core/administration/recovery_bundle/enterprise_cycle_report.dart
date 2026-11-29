import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';

class EnterpriseArchiveSummary {
  const EnterpriseArchiveSummary(
      this.fingerprint, this.digest, this.records, this.bytes,
      {this.runId, this.assets});
  final String fingerprint, digest;
  final int records, bytes;
  final String? runId;
  final int? assets;
  factory EnterpriseArchiveSummary.parse(Object? raw,
      {required bool academic}) {
    final keys = academic
        ? {'runId', 'bundleDigest', 'fingerprint', 'records', 'assets', 'bytes'}
        : {'fingerprint', 'digest', 'records', 'bytes'};
    if (raw is! Map || !BundleReportContract.exact(raw, keys)) {
      throw const FormatException('Enterprise archive fields');
    }
    final records = BundleReportContract.count(raw['records'], 0, 6000),
        assets = academic
            ? BundleReportContract.count(raw['assets'], 0, 1200)
            : null;
    if (assets != null && assets > records) {
      throw const FormatException('Enterprise archive totals');
    }
    return EnterpriseArchiveSummary(
        BundleReportContract.hash(raw['fingerprint']),
        BundleReportContract.hash(raw[academic ? 'bundleDigest' : 'digest']),
        records,
        BundleReportContract.count(
            raw['bytes'],
            1,
            academic
                ? 180 * 1024 * 1024
                : ((32 * 1024 * 1024 + 100000 + 2) ~/ 3) * 4 + 512),
        runId: academic ? BundleReportContract.run(raw['runId']) : null,
        assets: assets);
  }
}

class EnterpriseCycleReport {
  const EnterpriseCycleReport._(
      this.runId,
      this.approval,
      this.planDigest,
      this.started,
      this.finished,
      this.stage,
      this.status,
      this.academic,
      this.policy);
  static const maxBytes = 16384,
      stages = ['academic', 'policy', 'replica', 'complete'];
  final String runId, approval, planDigest, stage, status;
  final DateTime started, finished;
  final EnterpriseArchiveSummary? academic, policy;
  factory EnterpriseCycleReport.parse(
      List<int> bytes, String institution, String source) {
    final r = BundleReportContract.decode(bytes, institution, source,
        maxBytes: maxBytes,
        scope: 'institution_enterprise_cycle_v1',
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
          'academic',
          'policy',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    final stage = r['stage'],
        status = r['status'],
        start = BundleReportContract.date(r['startedAt']),
        end = BundleReportContract.date(r['finishedAt']);
    if (stage is! String ||
        !stages.contains(stage) ||
        status is! String ||
        !const {'verified', 'failed'}.contains(status) ||
        end.isBefore(start) ||
        (status == 'verified') != (stage == 'complete')) {
      throw const FormatException('Enterprise cycle stages');
    }
    final index = stages.indexOf(stage);
    if ((r['academic'] != null) != (index >= 1) ||
        (r['policy'] != null) != (index >= 2)) {
      throw const FormatException('Enterprise cycle state');
    }
    return EnterpriseCycleReport._(
        BundleReportContract.run(r['runId']),
        BundleReportContract.hash(r['approval']),
        BundlePlanDigest.verify(r),
        start,
        end,
        stage,
        status,
        index >= 1
            ? EnterpriseArchiveSummary.parse(r['academic'], academic: true)
            : null,
        index >= 2
            ? EnterpriseArchiveSummary.parse(r['policy'], academic: false)
            : null);
  }
}
