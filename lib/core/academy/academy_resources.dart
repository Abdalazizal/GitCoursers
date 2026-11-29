/// Resource lists for courses and units: a short title and a reference (a
/// file name, a link or a bibliographic note). Stored as plain text, never fetched.
class AcademyResources {
  static const maxEntries = 20;
  static const maxTitle = 120;
  static const maxRef = 300;

  /// Keeps well-formed entries only, up to 20 of them.
  static List<Map<String, String>> clean(Object? raw) {
    if (raw is! List) return [];
    final out = <Map<String, String>>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final title = value['title'];
      final ref = value['ref'];
      if (title is! String || ref is! String) continue;
      final t = title.trim();
      final r = ref.trim();
      if (t.isEmpty || t.length > maxTitle || r.length > maxRef) continue;
      out.add({'title': t, 'ref': r});
      if (out.length == maxEntries) break;
    }
    return out;
  }

  /// Parses one entry per line as "العنوان | المرجع". A line without a title is ignored.
  static List<Map<String, String>> parse(String text) {
    final rows = <Map<String, String>>[];
    for (final line in text.split('\n')) {
      final parts = line.split('|');
      final title = parts.first.trim();
      if (title.isEmpty) continue;
      rows.add({
        'title': title,
        'ref': parts.length > 1 ? parts.sublist(1).join('|').trim() : ''
      });
    }
    return clean(rows);
  }

  /// Back to editable text: one line per entry.
  static String format(Object? raw) => [
        for (final r in clean(raw))
          r['ref']!.isEmpty ? r['title']! : '${r['title']} | ${r['ref']}',
      ].join('\n');

  static List<String> fieldIssues(Map<String, dynamic> node) {
    final raw = node['resources'];
    if (raw == null) return const [];
    if (raw is! List || clean(raw).length != raw.length) {
      return ['موارد غير صالحة: ${node['id']}'];
    }
    return const [];
  }
}
