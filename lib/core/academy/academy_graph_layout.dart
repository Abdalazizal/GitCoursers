/// Layered layout for the prerequisite graph (item 10). A node's layer is the
/// longest chain of prerequisites above it, so every arrow points to a later layer.
class AcademyGraphLayout {
  /// Node id -> (layer, row). Nodes with no links are left out.
  static Map<String, ({int layer, int row})> place(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final titles = {
      for (final n in nodes) n['id'].toString(): n['title']?.toString() ?? ''
    };
    final prerequisites = <String, Set<String>>{};
    final involved = <String>{};
    for (final l in links) {
      final before = l['beforeId'].toString();
      final after = l['afterId'].toString();
      if (before == after ||
          !titles.containsKey(before) ||
          !titles.containsKey(after)) {
        continue;
      }
      prerequisites.putIfAbsent(after, () => <String>{}).add(before);
      involved
        ..add(before)
        ..add(after);
    }
    final layer = <String, int>{};
    int depth(String id, Set<String> visiting) {
      final known = layer[id];
      if (known != null) return known;
      if (!visiting.add(id)) {
        return 0; // Cycles are refused on save; guard anyway.
      }
      var d = 0;
      for (final p in prerequisites[id] ?? const <String>{}) {
        final candidate = depth(p, visiting) + 1;
        if (candidate > d) d = candidate;
      }
      visiting.remove(id);
      return layer[id] = d;
    }

    for (final id in involved) {
      depth(id, <String>{});
    }
    final byLayer = <int, List<String>>{};
    for (final id in involved) {
      byLayer.putIfAbsent(layer[id]!, () => []).add(id);
    }
    final placed = <String, ({int layer, int row})>{};
    for (final entry in byLayer.entries) {
      final ids = entry.value
        ..sort((a, b) {
          final byTitle = titles[a]!.compareTo(titles[b]!);
          return byTitle != 0 ? byTitle : a.compareTo(b);
        });
      for (var row = 0; row < ids.length; row++) {
        placed[ids[row]] = (layer: entry.key, row: row);
      }
    }
    return placed;
  }
}
