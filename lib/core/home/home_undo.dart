import 'dart:convert';

/// Undo a single task edit without reverting unrelated tasks changed later.
/// The original edited row is restored only if the current row exactly equals
/// the expected edited row. No global snapshot replacement.
class HomeUndo {
  static List<Map<String, dynamic>> restoreTask({
    required List<Map<String, dynamic>> before,
    required List<Map<String, dynamic>> after,
    required List<Map<String, dynamic>> current,
    required String id,
  }) {
    Map<String, dynamic>? find(List<Map<String, dynamic>> rows) {
      for (final r in rows) {
        if (r['id'] == id) return r;
      }
      return null;
    }

    final original = find(before);
    final expected = find(after);
    final actual = find(current);
    if (id.isEmpty ||
        original == null ||
        expected == null ||
        actual == null ||
        jsonEncode(expected) != jsonEncode(actual)) {
      throw StateError('تعذر التراجع: تغيّرت المهمة أو حُذفت');
    }
    return current
        .map((r) => r['id'] == id
            ? Map<String, dynamic>.from(original)
            : Map<String, dynamic>.from(r))
        .toList();
  }
}
