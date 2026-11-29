import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';
import 'enterprise_cycle_report.dart';

class EnterpriseCycleAuditSide {
  const EnterpriseCycleAuditSide(this.academic, this.policy);
  final String academic, policy;
  bool get verified => academic == 'verified' && policy == 'verified';
  factory EnterpriseCycleAuditSide.parse(Object? raw) {
    if (raw is! Map ||
        !BundleReportContract.exact(raw, {'academic', 'policy'})) {
      throw const FormatException('Audit side');
    }
    String status(Object? v) {
      if (v is! String ||
          !const {'verified', 'different', 'invalid', 'missing'}.contains(v)) {
        throw const FormatException('Audit status');
      }
      return v;
    }

    return EnterpriseCycleAuditSide(
        status(raw['academic']), status(raw['policy']));
  }
}

class EnterpriseCycleAuditReport {
  const EnterpriseCycleAuditReport._(
      this.runId,
      this.cycleDigest,
      this.checkedAt,
      this.primary,
      this.replica,
      this.matches,
      this.planDigest);
  final String runId, cycleDigest, planDigest;
  final DateTime checkedAt;
  final EnterpriseCycleAuditSide primary, replica;
  final bool matches;
  static const maxBytes = 16384;
  factory EnterpriseCycleAuditReport.parse(
      List<int> bytes, String inst, String source) {
    final r = BundleReportContract.decode(bytes, inst, source,
        maxBytes: maxBytes,
        scope: 'institution_enterprise_cycle_audit_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'runId',
          'cycleDigest',
          'checkedAt',
          'primary',
          'replica',
          'matches',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    final a = EnterpriseCycleAuditSide.parse(r['primary']),
        b = EnterpriseCycleAuditSide.parse(r['replica']);
    if (r['matches'] is! bool || r['matches'] != (a.verified && b.verified)) {
      throw const FormatException('Audit totals');
    }
    return EnterpriseCycleAuditReport._(
        BundleReportContract.run(r['runId']),
        BundleReportContract.hash(r['cycleDigest']),
        BundleReportContract.date(r['checkedAt']),
        a,
        b,
        r['matches'] as bool,
        BundlePlanDigest.verify(r));
  }
  bool matchesCycle(EnterpriseCycleReport r) =>
      r.status == 'verified' &&
      runId == r.runId &&
      cycleDigest == r.planDigest &&
      !checkedAt.isBefore(r.finished);
}
