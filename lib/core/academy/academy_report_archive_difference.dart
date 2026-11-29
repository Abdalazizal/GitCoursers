import 'academy_enterprise_report.dart';
import 'academy_report_archive.dart';

class AcademyReportArchiveDifference {
  final Map<String, Map<String, int>?> groups;
  const AcademyReportArchiveDifference._(this.groups);
  static AcademyReportArchiveDifference parse(
      Map<String, dynamic> response,
      String inst,
      AcademyReportArchiveEntry before,
      AcademyReportArchiveEntry after,
      {bool delegated = false}) {
    final c = response['comparison'];
    if (response['scope'] !=
            (delegated
                ? 'institution_delegated_report_archive'
                : 'institution_enterprise_report_archive') ||
        response['institutionId'] != inst ||
        c is! Map ||
        c['scope'] != 'stored_report_snapshot_difference_not_growth_rate' ||
        c['institutionId'] != inst ||
        c['days'] != before.days ||
        after.days != before.days ||
        c['beforeId'] != before.id ||
        c['afterId'] != after.id ||
        c['beforeToMs'] != before.toMs ||
        c['afterToMs'] != after.toMs ||
        before.toMs >= after.toMs ||
        c['groups'] is! Map) {
      throw const FormatException('archive compare');
    }
    final result = <String, Map<String, int>?>{};
    for (final g in AcademyEnterpriseReport.metricLabels.entries) {
      final row = c['groups'][g.key];
      if (row is! Map) throw const FormatException('group');
      if (row['status'] == 'unavailable') {
        result[g.key] = null;
        continue;
      }
      if (row['status'] != 'available' || row['values'] is! Map) {
        throw const FormatException('group');
      }
      final m = <String, int>{};
      for (final k in g.value.keys) {
        final d = row['values'][k];
        if (d is! Map ||
            d['before'] is! int ||
            d['after'] is! int ||
            d['delta'] is! int ||
            d['before'] < 0 ||
            d['after'] < 0 ||
            d['after'] - d['before'] != d['delta']) {
          throw const FormatException('delta');
        }
        m[k] = d['delta'] as int;
      }
      result[g.key] = Map.unmodifiable(m);
    }
    if (c['partial'] != result.values.any((x) => x == null)) {
      throw const FormatException('partial');
    }
    return AcademyReportArchiveDifference._(Map.unmodifiable(result));
  }
}
