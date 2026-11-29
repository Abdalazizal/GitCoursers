/// Explicit, deterministic record merge. Local wins on matching IDs unless
/// the caller chooses cloud precedence. No silent deletion of local records.
class SyncMerge {
  static List<Map<String, dynamic>> combine(
      List<Map<String, dynamic>> local, List<Map<String, dynamic>> remote,
      {bool cloudWins = false}) {
    final merged = <String, Map<String, dynamic>>{};
    for (final record in cloudWins ? local : remote) {
      merged[record['id'] as String] = Map<String, dynamic>.from(record);
    }
    for (final record in cloudWins ? remote : local) {
      merged[record['id'] as String] = Map<String, dynamic>.from(record);
    }
    return merged.values.toList();
  }

  static Map<String, List<Map<String, dynamic>>> mergeAll(
          Map<String, List<Map<String, dynamic>>> local,
          Map<String, List<Map<String, dynamic>>> remote,
          {bool cloudWins = false}) =>
      {
        for (final key in {...local.keys, ...remote.keys})
          key: combine(local[key] ?? [], remote[key] ?? [],
              cloudWins: cloudWins),
      };
}
