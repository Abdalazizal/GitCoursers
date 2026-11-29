import 'enterprise_cycle_report.dart';
import 'bundle_cycle_report.dart';

class EnterpriseCycleTimeline {
  const EnterpriseCycleTimeline._(this.rows);
  static const maxReports = 100;
  final List<EnterpriseCycleReport> rows;
  factory EnterpriseCycleTimeline.parse(
      List<List<int>> files, String institution, String source) {
    if (files.isEmpty || files.length > maxReports) {
      throw const FormatException('Report count');
    }
    final ids = <String, EnterpriseCycleReport>{};
    for (final file in files) {
      final r = EnterpriseCycleReport.parse(file, institution, source),
          previous = ids[r.runId];
      if (previous != null && previous.planDigest != r.planDigest) {
        throw const FormatException('Conflicting run reports');
      }
      ids[r.runId] = r;
    }
    final rows = ids.values.toList()
      ..sort((a, b) {
        final c = b.started.compareTo(a.started);
        return c == 0 ? a.runId.compareTo(b.runId) : c;
      });
    return EnterpriseCycleTimeline._(List.unmodifiable(rows));
  }
  List<EnterpriseCycleReport> filter(
      String status, String stage, String query) {
    final q = query.trim().toLowerCase();
    return rows
        .where((r) =>
            (status == 'all' || r.status == status) &&
            (stage == 'all' || r.stage == stage) &&
            [
              r.runId,
              r.started.toIso8601String(),
              r.academic?.runId ?? '',
              r.academic?.fingerprint ?? '',
              r.policy?.fingerprint ?? ''
            ].any((s) => s.toLowerCase().contains(q)))
        .toList(growable: false);
  }

  static bool matchesAcademic(EnterpriseCycleReport r, BundleCycleReport a) {
    final e = r.academic;
    return e != null &&
        a.status == 'verified' &&
        e.runId == a.runId &&
        e.fingerprint == a.fingerprint &&
        e.digest == a.bundleDigest &&
        e.records == a.records &&
        e.assets == a.assets &&
        e.bytes == a.bytes &&
        !a.started.isBefore(r.started) &&
        !a.finished.isAfter(r.finished);
  }
}
