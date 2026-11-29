import 'package:crypto/crypto.dart';
import 'cycle_report.dart';

/// A bounded, local timeline. Reports are not signed or proof of live storage.
class RecoveryCycleTimeline {
  RecoveryCycleTimeline._(this.rows);
  static const maxReports = 100;
  final List<RecoveryCycleReport> rows;
  factory RecoveryCycleTimeline.parse(
      Iterable<List<int>> files, String institution, String source) {
    final rows = <String, RecoveryCycleReport>{}, hashes = <String, String>{};
    var count = 0;
    for (final bytes in files) {
      if (++count > maxReports) {
        throw const FormatException('too many cycle reports');
      }
      final r = RecoveryCycleReport.parse(bytes, institution, source),
          hash = sha256.convert(bytes).toString();
      if (hashes.containsKey(r.runId) && hashes[r.runId] != hash) {
        throw const FormatException('conflicting cycle reports');
      }
      hashes[r.runId] = hash;
      rows[r.runId] = r;
    }
    if (count == 0) throw const FormatException('empty timeline');
    final ordered = rows.values.toList()
      ..sort((a, b) {
        final time = b.started.compareTo(a.started);
        return time != 0 ? time : a.runId.compareTo(b.runId);
      });
    return RecoveryCycleTimeline._(List.unmodifiable(ordered));
  }
  int count(String status) => rows.where((r) => r.status == status).length;
  List<RecoveryCycleReport> filter(String status, String query) {
    final q = query.trim().toLowerCase();
    return rows
        .where((r) =>
            (status == 'all' || r.status == status) &&
            (q.isEmpty ||
                r.runId.contains(q) ||
                r.approval.contains(q) ||
                r.started.toIso8601String().contains(q) ||
                (r.archive?.file.contains(q) ?? false)))
        .toList(growable: false);
  }
}
