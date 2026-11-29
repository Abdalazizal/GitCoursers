import 'inventory_entry.dart';

List<RecoveryInventoryEntry> filterRecoveryInventory(
    List<RecoveryInventoryEntry> entries, String filter, String query) {
  final needle = query.trim().toLowerCase();
  return entries.where((e) {
    final selected = switch (filter) {
      'verified' => e.verified,
      'unverified' => !e.verified,
      'candidate' => e.decision == 'review_candidate',
      'budget' => e.status == 'budget_exceeded',
      _ => true
    };
    return selected &&
        (needle.isEmpty || e.name.toLowerCase().contains(needle));
  }).toList(growable: false);
}
