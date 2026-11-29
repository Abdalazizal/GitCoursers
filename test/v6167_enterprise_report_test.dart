import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_enterprise_report.dart';
import 'package:smart_horizons_academy/core/academy/academy_enterprise_report_csv.dart';

Map<String, dynamic> data() => {
      'scope': AcademyEnterpriseReport.scope,
      'institutionId': 'school_01',
      'days': 7,
      'fromMs': 1800000000000 - 7 * 86400000,
      'toMs': 1800000000000,
      'partial': false,
      'groups': {
        for (final g in AcademyEnterpriseReport.metricLabels.entries)
          g.key: {
            'status': 'available',
            'inconsistent': false,
            'values': {for (final key in g.value.keys) key: 0}
          }
      }
    };
void main() {
  test('full report exports only aggregated fields and selected group', () {
    final r = AcademyEnterpriseReport.parse(data(), 'school_01', 7);
    final csv = AcademyEnterpriseReportCsv.render(r, group: 'wallets');
    expect(csv, contains('wallets'));
    expect(csv, isNot(contains('grants')));
    expect(csv, isNot(contains('studentUid')));
    expect(r.partial, isFalse);
  });
  test('unavailable report remains missing and is marked in CSV', () {
    final d = data();
    (d['groups'] as Map)['jobs'] = {'status': 'unavailable'};
    d['partial'] = true;
    final r = AcademyEnterpriseReport.parse(d, 'school_01', 7);
    expect(r.groups['jobs'], isNull);
    expect(AcademyEnterpriseReportCsv.render(r, group: 'jobs'),
        contains('unavailable'));
  });
  test('invalid identity and count reject the report', () {
    expect(() => AcademyEnterpriseReport.parse(data(), 'other', 7),
        throwsFormatException);
    final d = data();
    (((d['groups'] as Map)['jobs'] as Map)['values'] as Map)['total'] = -1;
    expect(() => AcademyEnterpriseReport.parse(d, 'school_01', 7),
        throwsFormatException);
  });
  test('CSV protects formula-like text', () {
    expect(AcademyEnterpriseReportCsv.cell('=1+1'), '"\'=1+1"');
    expect(AcademyEnterpriseReportCsv.cell('a"b'), '"a""b"');
  });
}
