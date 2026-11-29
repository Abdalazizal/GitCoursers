/// Pure, validated ordering for both touch drag-and-drop and accessible controls.
class HomeShortcutOrder {
  static List<String> move(List<String> current, String source, String target) {
    final result = List<String>.of(current);
    final from = result.indexOf(source);
    final to = result.indexOf(target);
    if (from < 0 || to < 0 || from == to) return result;
    result.removeAt(from);
    result.insert(to, source);
    return result;
  }

  static List<String> shift(List<String> current, String id, int delta) {
    final index = current.indexOf(id);
    if (index < 0 || (delta != -1 && delta != 1)) return List.of(current);
    final next = index + delta;
    if (next < 0 || next >= current.length) return List.of(current);
    return move(current, id, current[next]);
  }
}
