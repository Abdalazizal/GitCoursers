import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_report_reconciliation.dart';
import 'v6194_bundle_audit_report_test.dart' as a;
import 'v6194_bundle_cycle_report_test.dart' as c;

Map<String, dynamic> matched() {
  final r = a.report();
  r['checkedAt'] = '2026-11-27T00:02:00.000Z';
  r['rows'][0]['replica'] = a.verified();
  r['rows'][0]['status'] = 'matched';
  r['counts']['matched'] = 1;
  r['counts']['primary_only'] = 0;
  r['reviewRequired'] = false;
  return r;
}

void main() {
  test('matches both verified copies with completed cycle', () {
    final rows = BundleReportReconciliation.compare(
        [c.parse(c.report())], a.parse(matched()));
    expect(rows.single.status, 'matched');
    expect(BundleReportReconciliation.csv(rows), contains('matched'));
  });
  test('older inspection cannot establish match', () {
    final r = matched();
    r['checkedAt'] = '2026-11-27T00:00:00.000Z';
    expect(
        BundleReportReconciliation.compare([c.parse(c.report())], a.parse(r))
            .single
            .status,
        'older_audit');
  });
  test('missing replica remains a gap', () {
    final r = a.report();
    r['checkedAt'] = '2026-11-27T00:02:00.000Z';
    expect(
        BundleReportReconciliation.compare([c.parse(c.report())], a.parse(r))
            .single
            .status,
        'storage_gap');
  });
  test('matching replicas with different expected size fail comparison', () {
    expect(
        BundleReportReconciliation.compare([
          c.parse({...c.report(), 'bytes': 401})
        ], a.parse(matched()))
            .single
            .status,
        'different_content');
  });
  test('inspection without cycle is not a match', () {
    expect(
        BundleReportReconciliation.compare([], a.parse(matched()))
            .single
            .status,
        'no_cycle');
  });
  test('duplicate cycle input rejected', () {
    final cycle = c.parse(c.report());
    expect(
        () => BundleReportReconciliation.compare(
            [cycle, cycle], a.parse(matched())),
        throwsFormatException);
  });
}
