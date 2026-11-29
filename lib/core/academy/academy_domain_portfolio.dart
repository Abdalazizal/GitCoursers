import 'dart:convert';

/// Read-only domain portfolio computed from existing curriculum records.
/// Does not treat a published item as evidence of learner mastery.
class AcademyDomainPortfolio {
  static List<Map<String, dynamic>> summarize(
      List<Map<String, dynamic>> nodes) {
    final byId = <String, Map<String, dynamic>>{
      for (final row in nodes)
        if (row['id'] is String) row['id'] as String: row,
    };
    final result = <Map<String, dynamic>>[];
    for (final domain in nodes.where((row) => row['type'] == 'field')) {
      final id = domain['id']?.toString() ?? '';
      final related = <Map<String, dynamic>>[];
      for (final row in nodes) {
        if (row['id'] == id) continue;
        var cursor = row['parentId']?.toString() ?? '';
        final seen = <String>{row['id']?.toString() ?? ''};
        while (cursor.isNotEmpty && seen.add(cursor)) {
          if (cursor == id) {
            related.add(row);
            break;
          }
          cursor = byId[cursor]?['parentId']?.toString() ?? '';
        }
      }
      final active = related.where((row) => row['archived'] != true).toList();
      result.add(<String, dynamic>{
        'id': id,
        'title': domain['title']?.toString() ?? '',
        'archived': domain['archived'] == true,
        'total': related.length,
        'active': active.length,
        'published': active.where((row) => row['status'] == 'published').length,
        'draft': active.where((row) => row['status'] == 'draft').length,
        'lessons': active.where((row) => row['type'] == 'lesson').length,
        'skills': active.where((row) => row['type'] == 'skill').length,
        'withoutOutcome': active
            .where((row) =>
                (row['type'] == 'lesson' || row['type'] == 'skill') &&
                (row['outcome']?.toString().trim().isEmpty ?? true))
            .length,
      });
    }
    result
        .sort((a, b) => (a['title'] as String).compareTo(b['title'] as String));
    return result;
  }

  static String csv(List<Map<String, dynamic>> report) {
    String escape(Object? value) {
      var s = value?.toString() ?? '';
      // Neutralize formula injection in spreadsheet programs.
      if (s.isNotEmpty && '=+-@'.contains(s[0])) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    }

    final columns = [
      'id',
      'title',
      'total',
      'active',
      'published',
      'draft',
      'lessons',
      'skills',
      'withoutOutcome'
    ];
    return [
      columns.join(','),
      for (final row in report) columns.map((c) => escape(row[c])).join(',')
    ].join('\r\n');
  }

  static String jsonExport(List<Map<String, dynamic>> report) =>
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'schema': 'academy-domain-portfolio-v1',
        'readOnly': true,
        'domains': report,
      });
}
