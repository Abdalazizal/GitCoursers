import '../../catalog/section_records.dart';

class TemplateLibraryQuery {
  const TemplateLibraryQuery(
      {this.text = '',
      this.priority = 'all',
      this.sort = 'priority',
      this.archive = 'all',
      this.fieldKind = 'all'});
  final String text, priority, sort, archive, fieldKind;
  static int rank(Object? p) => p == 'high'
      ? 3
      : p == 'low'
          ? 1
          : 2;
  bool _matchesFields(Map<String, dynamic> row) {
    final rules = row['fieldRules'];
    final defined = rules is List ? rules.whereType<Map>().toList() : <Map>[];
    return fieldKind == 'all' ||
        (fieldKind == 'none'
            ? defined.isEmpty
            : fieldKind == 'visibility'
                ? defined.any((r) => r['visibleWhen'] != null)
                : fieldKind == 'conditional'
                    ? defined.any((r) => r['requiredWhen'] != null)
                    : fieldKind == 'required'
                        ? defined.any((r) =>
                            r['required'] == true || r['requiredWhen'] != null)
                        : defined.any((r) => r['kind'] == fieldKind));
  }

  List<Map<String, dynamic>> apply(List<Map<String, dynamic>> source) {
    final q = SectionRecords.normalized(text);
    final rows = source
        .where((r) =>
            _matchesFields(r) &&
            (archive == 'all' ||
                (r['archived'] == true) == (archive == 'archived')) &&
            (priority == 'all' || (r['priority'] ?? 'normal') == priority) &&
            (q.isEmpty ||
                SectionRecords.normalized(
                        '${r['title']} ${r['description']} ${r['markdown']}')
                    .contains(q)))
        .toList();
    rows.sort((a, b) {
      final by = switch (sort) {
        'title' => SectionRecords.normalized('${a['title']}')
            .compareTo(SectionRecords.normalized('${b['title']}')),
        'version' => (b['version'] as int).compareTo(a['version'] as int),
        'updated' => 0,
        _ => rank(b['priority']).compareTo(rank(a['priority']))
      };
      if (by != 0) return by;
      final date = '${b['updatedAt']}'.compareTo('${a['updatedAt']}');
      return date != 0 ? date : '${a['id']}'.compareTo('${b['id']}');
    });
    return rows;
  }
}
