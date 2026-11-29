import '../catalog/section_records.dart';
import 'knowledge_folders.dart';
import 'knowledge_studio.dart';
import 'knowledge_text_match.dart';

/// Search helpers for summaries: highlighting, sorting, the source, subject and date filters,
/// and saved searches. Matching is shared with KnowledgeStudio.search through TextMatch.
class KnowledgeSearch {
  const KnowledgeSearch._();

  static const savedKey = 'knowledge_saved_searches_v1';
  static const maxSavedSearches = 50;
  static const sortModes = {
    'updated': 'الأحدث تعديلًا',
    'oldest': 'الأقدم تعديلًا',
    'title': 'العنوان',
    'version': 'الأعلى إصدارًا',
  };
  static const dateRanges = {
    'any': 'كل الأوقات',
    'week': 'آخر 7 أيام',
    'month': 'آخر 30 يومًا'
  };

  /// Matches are marked in [text]. See TextMatch.highlight.
  static List<({String text, bool hit})> highlight(String text, String query) =>
      TextMatch.highlight(text, query);

  /// The subject of a summary: its top-level folder. "المادة" has no separate field, so the
  /// first folder segment stands in for it.
  static String subjectOf(Map<String, dynamic> doc) =>
      KnowledgeFolders.normalizePath('${doc['folder']}')
          .split(KnowledgeFolders.separator)
          .first;

  /// Distinct subjects in use, as written, sorted. Spellings that differ only by diacritics or
  /// letter variants count as one subject; the first spelling seen is shown.
  static List<String> subjects(List<Map<String, dynamic>> docs) {
    final shown = <String, String>{};
    for (final d in docs) {
      final name = subjectOf(d);
      if (name.isNotEmpty) {
        shown.putIfAbsent(SectionRecords.normalized(name), () => name);
      }
    }
    return shown.values.toList()..sort();
  }

  /// Stable sort: equal items keep their order. Unknown modes fall back to "updated".
  static List<Map<String, dynamic>> sortBy(
      List<Map<String, dynamic>> docs, String mode) {
    int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
      final byUpdated = '${b['updatedAt']}'.compareTo('${a['updatedAt']}');
      switch (mode) {
        case 'oldest':
          return -byUpdated;
        case 'title':
          return SectionRecords.normalized('${a['title']}')
              .compareTo(SectionRecords.normalized('${b['title']}'));
        case 'version':
          final v = ((b['version'] as int?) ?? 0)
              .compareTo((a['version'] as int?) ?? 0);
          return v != 0 ? v : byUpdated;
        default:
          return byUpdated;
      }
    }

    final indexed = [
      for (var i = 0; i < docs.length; i++) (i: i, doc: docs[i])
    ];
    indexed.sort((a, b) {
      final c = compare(a.doc, b.doc);
      return c != 0 ? c : a.i.compareTo(b.i);
    });
    return [for (final e in indexed) e.doc];
  }

  /// Applies the source, subject and date filters, then sorts. The query, folder, tag, archive
  /// and status filters are applied by KnowledgeStudio.search.
  static List<Map<String, dynamic>> apply(List<Map<String, dynamic>> docs,
      {String source = '',
      String subject = '',
      DateTime? updatedSince,
      String sort = 'updated'}) {
    final src = SectionRecords.normalized(source);
    final subj = SectionRecords.normalized(subject);
    final since = updatedSince?.toUtc();
    final kept = docs.where((d) {
      if (src.isNotEmpty &&
          !SectionRecords.normalized('${d['sourceRef']}').contains(src)) {
        return false;
      }
      if (subj.isNotEmpty && SectionRecords.normalized(subjectOf(d)) != subj) {
        return false;
      }
      if (since != null) {
        final edited = DateTime.tryParse('${d['updatedAt']}');
        if (edited == null || edited.toUtc().isBefore(since)) return false;
      }
      return true;
    }).toList();
    return sortBy(kept, sortModes.containsKey(sort) ? sort : 'updated');
  }

  /// Rules for saved searches: bounded count, unique ids, unique names after normalisation,
  /// and only known sort, date and status values. The subject is optional.
  static List<String> validateSaved(List<Map<String, dynamic>> rows) {
    if (rows.length > maxSavedSearches) {
      return ['العدد الأقصى للبحوث المحفوظة هو $maxSavedSearches'];
    }
    final ids = <String>{};
    final names = <String>{};
    for (final r in rows) {
      final id = r['id'];
      if (id is! String || id.isEmpty || !ids.add(id)) {
        return ['معرّف بحث محفوظ مكرر أو غير صالح'];
      }
      final name = r['name'];
      if (name is! String || name.trim().isEmpty || name.length > 60) {
        return ['اسم البحث المحفوظ فارغ أو أطول من 60 حرفًا'];
      }
      if (!names.add(SectionRecords.normalized(name))) {
        return ['اسم بحث محفوظ مكرر: $name'];
      }
      final query = r['query'];
      if (query is! String || query.length > 200) {
        return ['نص بحث محفوظ غير صالح: $name'];
      }
      final sort = r['sort'];
      if (sort is! String || !sortModes.containsKey(sort)) {
        return ['ترتيب محفوظ غير معروف: $name'];
      }
      final date = r['date'];
      if (date is! String || !dateRanges.containsKey(date)) {
        return ['مدة محفوظة غير معروفة: $name'];
      }
      final status = r['status'];
      if (status is! String ||
          !(status.isEmpty || KnowledgeStudio.statuses.contains(status))) {
        return ['حالة محفوظة غير معروفة: $name'];
      }
      final folder = r['folder'];
      if (folder is! String || (folder.isNotEmpty && folder.length > 80)) {
        return ['مجلد محفوظ غير صالح: $name'];
      }
      if (r['archived'] is! bool) {
        return ['حالة الأرشيف المحفوظة غير صالحة: $name'];
      }
      final tags = r['tags'];
      if (tags is! List || tags.any((t) => t is! String)) {
        return ['وسوم محفوظة غير صالحة: $name'];
      }
      final source = r['source'];
      if (source is! String || source.length > 100) {
        return ['مصدر محفوظ غير صالح: $name'];
      }
      final subject = r['subject'];
      if (subject != null && (subject is! String || subject.length > 80)) {
        return ['مادة محفوظة غير صالحة: $name'];
      }
    }
    return [];
  }

  /// Saves the filters under [name]. A name that already exists (after normalisation) is
  /// replaced and keeps its id.
  static List<Map<String, dynamic>> upsertSaved(List<Map<String, dynamic>> rows,
      {required String name,
      required Map<String, dynamic> filters,
      DateTime? now}) {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 60) {
      throw const FormatException('اكتب اسمًا للبحث لا يزيد على 60 حرفًا');
    }
    final key = SectionRecords.normalized(clean);
    final existing = rows
        .where((r) => SectionRecords.normalized('${r['name']}') == key)
        .toList();
    if (existing.isEmpty && rows.length >= maxSavedSearches) {
      throw FormatException(
          'العدد الأقصى للبحوث المحفوظة هو $maxSavedSearches');
    }
    final stamp = (now ?? DateTime.now());
    final id = existing.isEmpty
        ? 'saved_${stamp.microsecondsSinceEpoch}'
        : existing.first['id'];
    final row = {
      ...filters,
      'id': id,
      'name': clean,
      'updatedAt': stamp.toUtc().toIso8601String(),
    };
    final next = [...rows.where((r) => r['id'] != id), row];
    final issues = validateSaved(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static List<Map<String, dynamic>> removeSaved(
          List<Map<String, dynamic>> rows, String id) =>
      rows.where((r) => r['id'] != id).toList();
}
