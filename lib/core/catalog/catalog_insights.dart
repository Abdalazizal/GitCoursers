import '../export/safe_csv.dart';

/// Offline catalog-level reporting over the generic workspaces.
/// Dedicated modules (lessons, tests, plans) remain the authoritative source
/// for their own progress and are deliberately NOT counted as generic records.
import 'section_records.dart';

class CatalogInsights {
  static const statuses = <String>['new', 'active', 'done'];

  static Map<String, dynamic> summarize(List<Map<String, dynamic>> sections,
      Map<String, List<Map<String, dynamic>>> records) {
    final perSection = <Map<String, dynamic>>[];
    var total = 0, done = 0, active = 0;
    for (final section in sections) {
      var sectionTotal = 0, sectionDone = 0, sectionActive = 0;
      for (final child in (section['children'] as List)) {
        if (child is! Map || child['id'] is! String) continue;
        final key =
            workspaceKey(section['id'].toString(), child['id'] as String);
        for (final record in records[key] ?? const <Map<String, dynamic>>[]) {
          if (SectionRecords.isArchived(record) ||
              SectionRecords.isTrashed(record)) {
            continue;
          }
          sectionTotal++;
          if (record['status'] == 'done') sectionDone++;
          if (record['status'] == 'active') sectionActive++;
        }
      }
      total += sectionTotal;
      done += sectionDone;
      active += sectionActive;
      perSection.add({
        'id': section['id'],
        'title': section['title'],
        'total': sectionTotal,
        'done': sectionDone,
        'active': sectionActive
      });
    }
    return {
      'total': total,
      'done': done,
      'active': active,
      'new': total - done - active,
      'sections': perSection
    };
  }

  static String workspaceKey(String sectionId, String childId) =>
      'section_content_${sectionId}_$childId';

  static List<Map<String, dynamic>> search(
    List<Map<String, dynamic>> sections,
    Map<String, List<Map<String, dynamic>>> records, {
    String query = '',
    String status = 'all',
    String? sectionId,
  }) {
    final q = SectionRecords.normalized(query);
    final matches = <Map<String, dynamic>>[];
    for (final section in sections) {
      final sid = section['id']?.toString() ?? '';
      if (sectionId != null && sid != sectionId) continue;
      for (final raw in (section['children'] as List)) {
        if (raw is! Map || raw['id'] is! String) continue;
        final child = Map<String, dynamic>.from(raw);
        final key = workspaceKey(sid, child['id'].toString());
        for (final row in records[key] ?? const <Map<String, dynamic>>[]) {
          if (SectionRecords.isArchived(row) || SectionRecords.isTrashed(row)) {
            continue;
          }
          if (status != 'all' && row['status'] != status) continue;
          if (!SectionRecords.normalized(
                  "${row['title'] ?? ''} ${row['body'] ?? ''} ${row['extra'] ?? ''} ${row['tags'] ?? ''} "
                  "${section['title']} ${child['title']}")
              .contains(q)) {
            continue;
          }
          matches.add({
            ...row,
            '_sectionId': sid,
            '_childId': child['id'],
            '_sectionTitle': section['title'],
            '_childTitle': child['title'],
            '_childKind': child['kind'],
            '_color': child['color'] ?? section['color']
          });
        }
      }
    }
    matches.sort((a, b) => (b['updatedAt']?.toString() ?? '')
        .compareTo(a['updatedAt']?.toString() ?? ''));
    return matches;
  }

  static String toCsv(Map<String, dynamic> summary) {
    String cell(Object? item) => SafeCsv.cell(item);
    final rows = <String>['section,records,active,done'];
    for (final entry in (summary['sections'] as List)) {
      final record = entry as Map;
      rows.add([
        record['title'],
        record['total'],
        record['active'],
        record['done']
      ].map(cell).join(','));
    }
    return '\uFEFF${rows.join('\r\n')}';
  }
}
