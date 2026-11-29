import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_budget.dart';

void main() {
  final valid = {
    'attempted': 128,
    'chargedBytes': 1048576,
    'skipped': 3,
    'maxAttempts': 128,
    'maxBytes': 1073741824
  };
  test('bounded inventory reports expose skipped count', () {
    expect(RecoveryInventoryBudget.parse(valid).skipped, 3);
  });
  test('reject impossible bytes and count', () {
    expect(() => RecoveryInventoryBudget.parse({...valid, 'chargedBytes': 0}),
        throwsFormatException);
    expect(() => RecoveryInventoryBudget.parse({...valid, 'attempted': 129}),
        throwsFormatException);
  });
  test('empty archive scan is valid', () {
    expect(
        RecoveryInventoryBudget.parse(
                {...valid, 'attempted': 0, 'chargedBytes': 0, 'skipped': 0})
            .attempted,
        0);
  });
}
