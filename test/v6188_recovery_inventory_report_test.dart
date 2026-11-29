import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_report.dart';

void main() {
  Map<String, dynamic> report() => {
        'scope': 'academic_archive_inventory_read_only',
        'institutionId': 'school_1',
        'sourceProject': 'source-project',
        'policy': {'keep': 2, 'days': 30},
        'ignoredCount': 0,
        'hold': true,
        'verified': 0,
        'unverified': 1,
        'reviewCandidates': 0,
        'deleted': 0,
        'dateBasis': 'unauthenticated_filename_utc_day',
        'entries': [
          {
            'name': 'academic-invalid.shcaenc',
            'status': 'unverified',
            'decision': 'hold_unverified'
          }
        ]
      };
  List<int> bytes(Map<String, dynamic> r) => utf8.encode(jsonEncode(r));
  test(
      'reports hold and unverified counts without treating file as authorization',
      () {
    final r = RecoveryInventoryReport.parse(bytes(report()), 'school_1');
    expect(r.hold, true);
    expect(r.unverified, 1);
  });
  test('rejects different institution, counts and deletion claims', () {
    expect(() => RecoveryInventoryReport.parse(bytes(report()), 'other'),
        throwsFormatException);
    for (final patch in [
      {'deleted': 1},
      {'verified': 2},
      {'hold': false},
      {'reviewCandidates': 1}
    ]) {
      expect(
          () => RecoveryInventoryReport.parse(
              bytes({...report(), ...patch}), 'school_1'),
          throwsFormatException);
    }
  });
}
