import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_entry.dart';

void main() {
  final fp = List.filled(64, 'a').join();
  Map<String, dynamic> valid() => {
        'name': 'academic-2026-01-01-$fp.shcaenc',
        'status': 'verified',
        'decision': 'recent',
        'day': '2026-01-01',
        'fingerprint': fp,
        'records': 7
      };
  test('parses verified metadata without archive content', () {
    final e = RecoveryInventoryEntry.fromJson(valid());
    expect(e.verified, true);
    expect(e.records, 7);
  });
  test('rejects inconsistent or unsafe file metadata', () {
    for (final patch in [
      {'name': '../backup'},
      {'records': -1},
      {'decision': 'hold_unverified'},
      {'day': '2026-02-30'}
    ]) {
      expect(() => RecoveryInventoryEntry.fromJson({...valid(), ...patch}),
          throwsFormatException);
    }
  });
}
