/// Dependency ordering independent of the template representation. Depth is
/// computed for every path, including shared prerequisites.
class TemplateDependencyGraph {
  static const maxDepth = 16;
  static List<String> order(Map<String, Set<String>> edges) {
    if (edges.length > 100) {
      throw const FormatException('عدد الحقول أكبر من الحد.');
    }
    final visiting = <String>{}, depths = <String, int>{}, result = <String>[];
    int visit(String name) {
      if (visiting.contains(name) || !edges.containsKey(name)) {
        throw const FormatException('توجد تبعية دائرية أو حقل مصدر غير موجود.');
      }
      if (depths.containsKey(name)) return depths[name]!;
      visiting.add(name);
      var depth = 0;
      for (final source in edges[name]!) {
        final next = 1 + visit(source);
        if (next > depth) depth = next;
      }
      if (depth > maxDepth) {
        throw const FormatException('سلسلة التبعيات تتجاوز 16 مستوى.');
      }
      visiting.remove(name);
      depths[name] = depth;
      result.add(name);
      return depth;
    }

    for (final name in edges.keys) {
      visit(name);
    }
    return List.unmodifiable(result);
  }
}
