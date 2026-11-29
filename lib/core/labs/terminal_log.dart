/// Saved terminal transcripts («حفظ الناتج»). A transcript is plain text kept
/// locally; it is never executed. Only the newest [maxEntries] are kept.
class TerminalLog {
  static const key = 'labs_terminal_logs_v1';
  static const maxEntries = 20;
  static const maxChars = 20000;

  static Map<String, dynamic> create({
    required String id,
    required List<String> lines,
    required DateTime at,
  }) {
    final cleanId = id.trim();
    if (cleanId.isEmpty) throw const FormatException('معرّف السجل مطلوب');
    final text = lines.join('\n');
    if (text.trim().isEmpty) throw const FormatException('لا يوجد ناتج لحفظه');
    if (text.length > maxChars) {
      throw const FormatException('الناتج يتجاوز الحد المسموح');
    }
    return {'id': cleanId, 'text': text, 'at': at.toUtc().toIso8601String()};
  }

  static List<Map<String, dynamic>> add(
      List<Map<String, dynamic>> existing, Map<String, dynamic> row) {
    if (existing.any((r) => r['id'] == row['id'])) {
      throw const FormatException('سجل مكرر');
    }
    final next = [...existing.map((r) => Map<String, dynamic>.from(r)), row];
    return next.length > maxEntries
        ? next.sublist(next.length - maxEntries)
        : next;
  }
}
