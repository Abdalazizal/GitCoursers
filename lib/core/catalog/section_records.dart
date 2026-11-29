/// Safe lifecycle and Arabic text search for legacy generic section records.
/// Archived records remain in the original key and can be restored, including
/// when earlier versions of the app did not provide the `archivedAt` field.
class SectionRecords {
  /// In the trash (soft deleted, see SectionRecordOps); excluded everywhere
  /// except the trash view.
  static bool isTrashed(Map<String, dynamic> record) =>
      record['deletedAt'] is String &&
      (record['deletedAt'] as String).isNotEmpty;

  static bool isArchived(Map<String, dynamic> record) =>
      record['archivedAt'] is String &&
      (record['archivedAt'] as String).isNotEmpty;

  static Map<String, dynamic> setArchived(Map<String, dynamic> record,
          {required bool archived, required DateTime now}) =>
      {
        ...record,
        if (archived) 'archivedAt': now.toIso8601String(),
        if (!archived) 'archivedAt': null,
        'updatedAt': now.toIso8601String(),
      };

  static String normalized(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool matches(Map<String, dynamic> record, String query) {
    final normalizedQuery = normalized(query);
    if (normalizedQuery.isEmpty) return true;
    final text = normalized([
      record['title'],
      record['body'],
      record['extra'],
      record['tags'],
    ].map((e) => e?.toString() ?? '').join(' '));
    return text.contains(normalizedQuery);
  }

  static List<Map<String, dynamic>> filtered(List<Map<String, dynamic>> records,
          {String query = '', String status = 'all', bool archived = false}) =>
      records
          .where((row) =>
              !isTrashed(row) &&
              isArchived(row) == archived &&
              (status == 'all' || row['status'] == status) &&
              matches(row, query))
          .toList();
}
