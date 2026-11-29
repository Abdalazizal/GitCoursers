import 'package:crypto/crypto.dart';
import 'bundle_cycle_report.dart';
import '../../export/safe_csv.dart';

class BundleCycleTimeline {
  BundleCycleTimeline._(this.rows);
  static const maxReports = 100;
  final List<BundleCycleReport> rows;
  factory BundleCycleTimeline.parse(
      Iterable<List<int>> files, String inst, String source) {
    final byId = <String, BundleCycleReport>{}, hashes = <String, String>{};
    var count = 0;
    for (final bytes in files) {
      if (++count > maxReports) throw const FormatException('too many reports');
      final r = BundleCycleReport.parse(bytes, inst, source),
          hash = sha256.convert(bytes).toString();
      if (hashes.containsKey(r.runId) && hashes[r.runId] != hash) {
        throw const FormatException('conflicting reports');
      }
      hashes[r.runId] = hash;
      byId[r.runId] = r;
    }
    if (count == 0) throw const FormatException('empty report list');
    final sorted = byId.values.toList()
      ..sort((a, b) {
        final d = b.started.compareTo(a.started);
        return d == 0 ? a.runId.compareTo(b.runId) : d;
      });
    return BundleCycleTimeline._(List.unmodifiable(sorted));
  }
  int count(String status) => rows.where((r) => r.status == status).length;
  List<BundleCycleReport> filter(String status, String stage, String query) {
    final q = query.trim().toLowerCase();
    return rows
        .where((r) =>
            (status == 'all' || r.status == status) &&
            (stage == 'all' || r.stage == stage) &&
            (q.isEmpty ||
                r.runId.contains(q) ||
                r.approval.contains(q) ||
                r.started.toIso8601String().contains(q) ||
                (r.fingerprint?.contains(q) ?? false) ||
                (r.bundleDigest?.contains(q) ?? false)))
        .toList();
  }

  static String csv(Iterable<BundleCycleReport> rows) {
    final out = StringBuffer('\uFEFF');
    void line(List<Object?> fields) => out.writeln(
        fields.map((v) => SafeCsv.cell(v, singleLine: true)).join(','));
    line([
      'run_id',
      'started_utc',
      'finished_utc',
      'status',
      'stage',
      'records',
      'assets',
      'bytes',
      'fingerprint',
      'bundle_digest',
      'approval'
    ]);
    for (final r in rows) {
      line([
        r.runId,
        r.started.toIso8601String(),
        r.finished.toIso8601String(),
        r.status,
        r.stage,
        r.records,
        r.assets,
        r.bytes,
        r.fingerprint,
        r.bundleDigest,
        r.approval
      ]);
    }
    return out.toString();
  }
}
