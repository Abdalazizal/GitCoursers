import 'inventory_entry.dart';

/// Simulates retention from an already loaded, unsigned report. Never operates
/// on files; dates in names are untrusted and the clock is the local device.
class RecoveryInventoryScenario {
  const RecoveryInventoryScenario(
      {required this.hold,
      required this.decisions,
      required this.distinct,
      required this.future});
  final bool hold;
  final Map<String, String> decisions;
  final int distinct, future;
  int get candidates =>
      decisions.values.where((d) => d == 'review_candidate').length;
  static RecoveryInventoryScenario evaluate(
      List<RecoveryInventoryEntry> entries,
      {required int keep,
      required int days,
      required DateTime now}) {
    if (keep < 2 ||
        keep > 100 ||
        days < 1 ||
        days > 3650 ||
        entries.length > 500 ||
        entries.map((e) => e.name).toSet().length != entries.length) {
      throw const FormatException('invalid scenario');
    }
    final valid = <(RecoveryInventoryEntry, DateTime, String)>[];
    for (final e in entries.where((e) => e.verified)) {
      final match =
          RegExp(r'^academic-(\d{4}-\d{2}-\d{2})-([a-f0-9]{64})\.shcaenc$')
              .firstMatch(e.name);
      if (match == null || match.group(1) != e.day) {
        throw const FormatException('invalid verified archive');
      }
      final date = DateTime.tryParse('${e.day}T00:00:00Z');
      if (date == null || date.toIso8601String().substring(0, 10) != e.day) {
        throw const FormatException('invalid date');
      }
      valid.add((e, date, match.group(2)!));
    }
    valid.sort((a, b) {
      final date = b.$2.compareTo(a.$2);
      return date == 0 ? a.$1.name.compareTo(b.$1.name) : date;
    });
    final distinct = valid.map((r) => r.$3).toSet(),
        future = valid.where((r) => r.$2.isAfter(now)).length;
    final hold =
        valid.length != entries.length || future > 0 || distinct.length < keep;
    final protected = distinct.take(keep).toSet(), seen = <String>{};
    final decisions = <String, String>{};
    for (final r in valid) {
      decisions[r.$1.name] = hold
          ? 'inventory_hold'
          : !r.$2.isBefore(now.subtract(Duration(days: days)))
              ? 'recent'
              : protected.contains(r.$3) && !seen.contains(r.$3)
                  ? 'minimum_distinct_snapshots'
                  : 'review_candidate';
      seen.add(r.$3);
    }
    for (final e in entries.where((e) => !e.verified)) {
      decisions[e.name] = 'hold_unverified';
    }
    return RecoveryInventoryScenario(
        hold: hold,
        decisions: Map.unmodifiable(decisions),
        distinct: distinct.length,
        future: future);
  }
}
