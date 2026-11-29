import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_entry.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_scenario.dart';

void main() {
  RecoveryInventoryEntry entry(String day, String char) =>
      RecoveryInventoryEntry(
          name: 'academic-$day-${List.filled(64, char).join()}.shcaenc',
          status: 'verified',
          decision: 'recent',
          day: day,
          records: 5);
  final now = DateTime.utc(2026, 4, 1);
  test('scenario preserves minimum distinct fingerprints and recent files', () {
    final entries = [
      entry('2026-01-01', 'a'),
      entry('2026-02-01', 'b'),
      entry('2026-03-20', 'c')
    ];
    final r = RecoveryInventoryScenario.evaluate(entries,
        keep: 2, days: 10, now: now);
    expect(r.candidates, 1);
    expect(
        RecoveryInventoryScenario.evaluate(entries, keep: 3, days: 60, now: now)
            .candidates,
        0);
  });
  test('future or unverified entries stop the review policy', () {
    final entries = [entry('2026-01-01', 'a'), entry('2026-05-01', 'b')];
    final r = RecoveryInventoryScenario.evaluate(entries,
        keep: 2, days: 10, now: now);
    expect(r.hold, true);
    expect(r.future, 1);
    expect(r.candidates, 0);
  });
}
