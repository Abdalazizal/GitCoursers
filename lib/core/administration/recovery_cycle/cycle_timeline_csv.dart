import '../../export/safe_csv.dart';
import 'cycle_report.dart';

class RecoveryCycleTimelineCsv {
  static String encode(Iterable<RecoveryCycleReport> rows) {
    final out = StringBuffer('\uFEFF');
    void line(List<Object?> values) => out.writeln(
        values.map((v) => SafeCsv.cell(v, singleLine: true)).join(','));
    line([
      'run_id',
      'started_utc',
      'finished_utc',
      'status',
      'stage',
      'archive_records',
      'primary_verified',
      'replica_verified',
      'primary_only_files',
      'replica_only_files',
      'approval'
    ]);
    for (final r in rows) {
      line([
        r.runId,
        r.started.toIso8601String(),
        r.finished.toIso8601String(),
        r.status,
        r.stage,
        r.archive?.records,
        r.primary?.verified,
        r.secondary?.verified,
        r.coverage?.primaryOnlyFiles,
        r.coverage?.replicaOnlyFiles,
        r.approval
      ]);
    }
    return out.toString();
  }
}
