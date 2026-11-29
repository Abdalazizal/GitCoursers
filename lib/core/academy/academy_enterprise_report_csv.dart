import '../export/safe_csv.dart';
import 'academy_enterprise_report.dart';

/// Export only aggregate fields and their provenance. No student identifiers,
/// grant tokens, reasons, or document contents are exported.
class AcademyEnterpriseReportCsv {
  static String cell(Object? value) => SafeCsv.cell(value);
  static String render(AcademyEnterpriseReport report, {String? group}) {
    if (group != null &&
        !AcademyEnterpriseReport.metricLabels.containsKey(group)) {
      throw ArgumentError('group');
    }
    final rows = <List<Object?>>[
      [
        'institution',
        'from_utc',
        'to_utc',
        'scope',
        'group',
        'metric',
        'count',
        'status'
      ]
    ];
    final from = DateTime.fromMillisecondsSinceEpoch(report.fromMs, isUtc: true)
            .toIso8601String(),
        to = DateTime.fromMillisecondsSinceEpoch(report.toMs, isUtc: true)
            .toIso8601String();
    for (final g in AcademyEnterpriseReport.metricLabels.entries) {
      if (group != null && group != g.key) continue;
      final values = report.groups[g.key];
      for (final key in g.value.keys) {
        rows.add([
          report.institutionId,
          from,
          to,
          AcademyEnterpriseReport.scope,
          g.key,
          key,
          values?[key],
          values == null
              ? 'unavailable'
              : report.inconsistent.contains(g.key)
                  ? 'inconsistent'
                  : 'stored_count'
        ]);
      }
    }
    return rows.map((r) => r.map(cell).join(',')).join('\r\n');
  }
}
