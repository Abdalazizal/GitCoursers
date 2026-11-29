import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_entry.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_filter.dart';

void main() {
  const rows = [
    RecoveryInventoryEntry(
        name: 'file-a', status: 'verified', decision: 'recent'),
    RecoveryInventoryEntry(
        name: 'file-b', status: 'unverified', decision: 'hold_unverified'),
    RecoveryInventoryEntry(
        name: 'file-c', status: 'verified', decision: 'review_candidate')
  ];
  test('filters by decision and name without mutating list', () {
    expect(
        filterRecoveryInventory(rows, 'candidate', '').single.name, 'file-c');
    expect(filterRecoveryInventory(rows, 'unverified', 'FILE-B').length, 1);
    expect(filterRecoveryInventory(rows, 'verified', 'file-b'), isEmpty);
    expect(rows.length, 3);
  });
}
