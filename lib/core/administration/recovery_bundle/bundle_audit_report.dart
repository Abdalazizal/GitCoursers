import 'bundle_report_contract.dart';
import 'bundle_audit_side.dart';
import '../../export/safe_csv.dart';

class BundleAuditRow {
  const BundleAuditRow(this.runId, this.status, this.primary, this.replica);
  final String runId, status;
  final BundleAuditSide primary, replica;
  static String compare(BundleAuditSide a, BundleAuditSide b) {
    if (a.status == 'verified' && b.status == 'verified') {
      return a.bundleDigest == b.bundleDigest ? 'matched' : 'different';
    }
    if (a.status == 'verified' && b.status == 'missing') return 'primary_only';
    if (a.status == 'missing' && b.status == 'verified') return 'replica_only';
    if (a.status == 'missing' && b.status == 'missing') return 'missing';
    return 'review';
  }

  factory BundleAuditRow.parse(Object? raw) {
    if (raw is! Map ||
        !BundleReportContract.exact(
            raw, {'runId', 'primary', 'replica', 'status'})) {
      throw const FormatException('audit row');
    }
    final a = BundleAuditSide.parse(raw['primary']),
        b = BundleAuditSide.parse(raw['replica']),
        status = compare(a, b);
    if (raw['status'] != status) throw const FormatException('audit status');
    if (status == 'matched' &&
        (a.fingerprint != b.fingerprint ||
            a.records != b.records ||
            a.assets != b.assets ||
            a.bytes != b.bytes)) {
      throw const FormatException('matched data mismatch');
    }
    return BundleAuditRow(BundleReportContract.run(raw['runId']), status, a, b);
  }
}

class BundleAuditReport {
  BundleAuditReport._(this.rows, this.checkedAt, this.reviewRequired);
  static const maxBytes = 65536,
      states = [
        'matched',
        'different',
        'primary_only',
        'replica_only',
        'missing',
        'review'
      ];
  final List<BundleAuditRow> rows;
  final DateTime checkedAt;
  final bool reviewRequired;
  factory BundleAuditReport.parse(
      List<int> raw, String institution, String source) {
    final r = BundleReportContract.decode(raw, institution, source,
        maxBytes: maxBytes,
        scope: 'academic_media_bundle_pair_audit_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'rows',
          'counts',
          'reviewRequired',
          'deleted',
          'remoteWrites',
          'checkedAt'
        });
    final data = r['rows'];
    if (data is! List || data.isEmpty || data.length > 20) {
      throw const FormatException('audit rows');
    }
    final rows = data.map(BundleAuditRow.parse).toList();
    if (rows.map((v) => v.runId).toSet().length != rows.length) {
      throw const FormatException('duplicate runs');
    }
    final counts = r['counts'];
    if (counts is! Map ||
        !BundleReportContract.exact(counts, states.toSet()) ||
        states
            .any((s) => counts[s] != rows.where((r) => r.status == s).length)) {
      throw const FormatException('audit summary');
    }
    final review = rows.any((v) => v.status != 'matched');
    if (r['reviewRequired'] != review) {
      throw const FormatException('audit review status');
    }
    return BundleAuditReport._(List.unmodifiable(rows),
        BundleReportContract.date(r['checkedAt']), review);
  }
  int count(String status) => rows.where((r) => r.status == status).length;
  List<BundleAuditRow> filter(String status, String query) {
    final q = query.trim().toLowerCase();
    return rows
        .where((r) =>
            (status == 'all' || r.status == status) &&
            (q.isEmpty ||
                r.runId.contains(q) ||
                (r.primary.bundleDigest?.contains(q) ?? false) ||
                (r.replica.bundleDigest?.contains(q) ?? false)))
        .toList();
  }

  static String csv(Iterable<BundleAuditRow> rows) {
    final out = StringBuffer('\uFEFF');
    void line(List<Object?> fields) => out.writeln(
        fields.map((v) => SafeCsv.cell(v, singleLine: true)).join(','));
    line([
      'run_id',
      'status',
      'primary_status',
      'primary_digest',
      'primary_records',
      'primary_assets',
      'primary_bytes',
      'replica_status',
      'replica_digest',
      'replica_records',
      'replica_assets',
      'replica_bytes'
    ]);
    for (final r in rows) {
      line([
        r.runId,
        r.status,
        r.primary.status,
        r.primary.bundleDigest,
        r.primary.records,
        r.primary.assets,
        r.primary.bytes,
        r.replica.status,
        r.replica.bundleDigest,
        r.replica.records,
        r.replica.assets,
        r.replica.bytes
      ]);
    }
    return out.toString();
  }
}
