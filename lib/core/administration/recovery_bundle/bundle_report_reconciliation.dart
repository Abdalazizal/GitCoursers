import 'bundle_cycle_report.dart';
import 'bundle_audit_report.dart';
import 'bundle_audit_side.dart';
import '../../export/safe_csv.dart';

class BundleReconciliationRow {
  const BundleReconciliationRow(
      this.runId, this.status, this.cycle, this.audit);
  final String runId, status;
  final BundleCycleReport? cycle;
  final BundleAuditRow? audit;
}

/// Compare *reported* results, never claim current live storage verification.
class BundleReportReconciliation {
  static const labels = {
    'matched': 'التقريران متوافقان',
    'no_cycle': 'لا يوجد تقرير دورة',
    'no_audit': 'لا يوجد تقرير فحص',
    'older_audit': 'الفحص أقدم من نهاية الدورة',
    'no_expected_digest': 'الدورة لم تثبت بصمة حزمة',
    'storage_gap': 'فجوة أو فشل فحص',
    'different_content': 'بصمة أو محتوى مختلف',
    'failed_cycle': 'الدورة غير مكتملة'
  };
  static bool matches(BundleCycleReport cycle, BundleAuditSide side) =>
      side.status == 'verified' &&
      side.bundleDigest == cycle.bundleDigest &&
      side.fingerprint == cycle.fingerprint &&
      side.records == cycle.records &&
      side.assets == cycle.assets &&
      side.bytes == cycle.bytes;
  static List<BundleReconciliationRow> compare(
      List<BundleCycleReport> cycles, BundleAuditReport audit) {
    if (cycles.length > 100 ||
        cycles.map((r) => r.runId).toSet().length != cycles.length) {
      throw const FormatException('Invalid cycle selection');
    }
    final c = {for (final row in cycles) row.runId: row},
        a = {for (final row in audit.rows) row.runId: row};
    final ids = {...c.keys, ...a.keys}.toList()..sort();
    return ids.map((id) {
      final cycle = c[id], row = a[id];
      final status = cycle == null
          ? 'no_cycle'
          : row == null
              ? 'no_audit'
              : audit.checkedAt.isBefore(cycle.finished)
                  ? 'older_audit'
                  : cycle.bundleDigest == null
                      ? 'no_expected_digest'
                      : row.status != 'matched'
                          ? 'storage_gap'
                          : !matches(cycle, row.primary) ||
                                  !matches(cycle, row.replica)
                              ? 'different_content'
                              : cycle.status != 'verified'
                                  ? 'failed_cycle'
                                  : 'matched';
      return BundleReconciliationRow(id, status, cycle, row);
    }).toList(growable: false);
  }

  static String csv(Iterable<BundleReconciliationRow> rows) {
    final b = StringBuffer('\uFEFF');
    void line(List<Object?> cells) => b
        .writeln(cells.map((v) => SafeCsv.cell(v, singleLine: true)).join(','));
    line([
      'run_id',
      'comparison',
      'cycle_status',
      'cycle_finished_utc',
      'expected_digest',
      'audit_status',
      'primary_digest',
      'replica_digest'
    ]);
    for (final r in rows) {
      line([
        r.runId,
        r.status,
        r.cycle?.status,
        r.cycle?.finished.toIso8601String(),
        r.cycle?.bundleDigest,
        r.audit?.status,
        r.audit?.primary.bundleDigest,
        r.audit?.replica.bundleDigest
      ]);
    }
    return b.toString();
  }
}
