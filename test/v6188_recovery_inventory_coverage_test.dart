import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_coverage.dart';

void main() {
  test('coverage validates metadata, including invalid date and empty result',
      () {
    final m = {
      'dateBasis': 'unauthenticated_filename_utc_day',
      'verifiedDays': 2,
      'newestNamedDay': '2026-04-01',
      'oldestNamedDay': '2026-03-20',
      'daysSinceNewestNamedDay': 1
    };
    expect(RecoveryInventoryCoverage.parse(m).age, 1);
    expect(
        () => RecoveryInventoryCoverage.parse(
            {...m, 'newestNamedDay': '2026-02-30'}),
        throwsFormatException);
    expect(() => RecoveryInventoryCoverage.parse({...m, 'verifiedDays': 0}),
        throwsFormatException);
  });
}
