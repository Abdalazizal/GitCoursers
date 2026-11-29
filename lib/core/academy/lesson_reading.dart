import 'academy_curriculum.dart';

class LessonReading {
  static const maxNotesPerLesson = 500;
  static const key = 'academy_lesson_reading_v1';
  static Map<String, dynamic> lesson(
      String id, List<Map<String, dynamic>> nodes) {
    final row =
        nodes.where((n) => n['id'] == id && n['type'] == 'lesson').firstOrNull;
    if (row == null || !AcademyCurriculum.isVisible(id, nodes)) {
      throw StateError('الدرس غير متاح: حُذف أو سُحب من النشر أو أُرشف');
    }
    return row;
  }

  static List<String> paragraphs(Map<String, dynamic> node) =>
      (node['body']?.toString() ?? '')
          .split(RegExp(r'\n\s*\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

  /// Supports older records without archived/updatedAt/readability settings.
  /// The lesson/source identity and original quote remain immutable.
  static List<String> validate(List<Map<String, dynamic>> records) {
    final issues = <String>[];
    final ids = <String>{};
    for (final r in records) {
      final id = r['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        issues.add('معرف قراءة مكرر أو غير صالح');
      }
      if (r['paragraph'] is! int || (r['paragraph'] as int) < 0) {
        issues.add('موضع قراءة غير صالح');
      }
      if (r['sourceVersion'] is! String ||
          DateTime.tryParse(r['sourceVersion'] as String) == null) {
        issues.add('نسخة مصدر غير صالحة');
      }
      if (r.containsKey('updatedAt') &&
          DateTime.tryParse(r['updatedAt']?.toString() ?? '') == null) {
        issues.add('وقت حفظ القراءة غير صالح');
      }
      if (r.containsKey('textScale') &&
          (r['textScale'] is! num ||
              (r['textScale'] as num) < 0.8 ||
              (r['textScale'] as num) > 1.8)) {
        issues.add('حجم نص القراءة خارج الحدود');
      }
      if (r.containsKey('lineHeight') &&
          (r['lineHeight'] is! num ||
              (r['lineHeight'] as num) < 1.4 ||
              (r['lineHeight'] as num) > 2.2)) {
        issues.add('تباعد أسطر القراءة خارج الحدود');
      }
      final notes = r['notes'];
      if (notes is! List || notes.length > maxNotesPerLesson) {
        issues.add('ملاحظات غير صالحة أو تجاوزت الحد المسموح');
        continue;
      }
      final noteIds = <String>{};
      for (final n in notes) {
        if (n is! Map) {
          issues.add('ملاحظة غير صالحة');
          continue;
        }
        final noteId = n['id'];
        final created = DateTime.tryParse(n['createdAt']?.toString() ?? '');
        final updated = n.containsKey('updatedAt')
            ? DateTime.tryParse(n['updatedAt']?.toString() ?? '')
            : null;
        if (noteId is! String ||
            noteId.trim().isEmpty ||
            noteId.length > 120 ||
            !noteIds.add(noteId) ||
            n['text'] is! String ||
            (n['text'] as String).trim().isEmpty ||
            (n['text'] as String).length > 20000 ||
            n['quote'] is! String ||
            (n['quote'] as String).length > 20000 ||
            n['sourceVersion'] is! String ||
            DateTime.tryParse(n['sourceVersion'] as String) == null ||
            n['paragraph'] is! int ||
            (n['paragraph'] as int) < 0 ||
            created == null ||
            (n.containsKey('updatedAt') &&
                (updated == null || updated.isBefore(created))) ||
            (n.containsKey('archived') && n['archived'] is! bool)) {
          issues.add('بيانات ملاحظة غير صالحة');
        }
      }
    }
    return issues;
  }

  /// Creates a checkpoint without losing private notes or reader preferences.
  static Map<String, dynamic> checkpoint(
      Map<String, dynamic> node, int paragraph, Map<String, dynamic>? old,
      {DateTime? now, double? textScale, double? lineHeight}) {
    final count = paragraphs(node).length;
    if (count == 0 || paragraph < 0 || paragraph >= count) {
      throw const FormatException('الفقرة غير موجودة');
    }
    final result = <String, dynamic>{
      'id': node['id'],
      'paragraph': paragraph,
      'sourceVersion': node['updatedAt'],
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'notes': old?['notes'] ?? <dynamic>[],
      if (textScale != null || old?.containsKey('textScale') == true)
        'textScale': textScale ?? old!['textScale'],
      if (lineHeight != null || old?.containsKey('lineHeight') == true)
        'lineHeight': lineHeight ?? old!['lineHeight'],
    };
    final problems = validate([result]);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    return result;
  }

  /// Adds a sourced, editable personal annotation without changing the quote.
  static Map<String, dynamic> addNote(Map<String, dynamic> row,
      {required String noteId,
      required String text,
      required String quote,
      required int paragraph,
      required String sourceVersion,
      DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final next = <String, dynamic>{
      ...row,
      'notes': [
        ...row['notes'] as List,
        <String, dynamic>{
          'id': noteId,
          'text': text.trim(),
          'quote': quote,
          'paragraph': paragraph,
          'sourceVersion': sourceVersion,
          'createdAt': stamp,
        },
      ],
      'updatedAt': stamp,
    };
    final errors = validate([next]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return next;
  }

  /// Notes in the requested archive state, newest first (the order the reader shows).
  /// Returns copies, so the caller cannot change the saved record by accident.
  static List<Map<String, dynamic>> notesFor(Map<String, dynamic>? row,
          {required bool archived}) =>
      [
        for (final n in ((row?['notes'] as List?) ?? const [])
            .whereType<Map>()
            .toList()
            .reversed)
          if ((n['archived'] == true) == archived) Map<String, dynamic>.from(n),
      ];

  /// True when a note was written against an earlier version of the lesson.
  static bool fromOlderVersion(
          Map<dynamic, dynamic> note, Object? lessonUpdatedAt) =>
      note['sourceVersion'] != lessonUpdatedAt;

  /// Edit only the learner's annotation; never rewrite its original citation.
  /// Archive/restore is non-destructive so backup restores preserve the trail.
  static Map<String, dynamic> changeNote(
      Map<String, dynamic> row, String noteId,
      {String? text, bool? archived, DateTime? now}) {
    final existing = row['notes'] as List;
    if (!existing.any((note) => note is Map && note['id'] == noteId)) {
      throw StateError('الملاحظة لم تعد موجودة؛ أعد تحميل الصفحة');
    }
    if (text == null && archived == null) {
      throw ArgumentError('لم يحدد أي تعديل للملاحظة');
    }
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final changed = <String, dynamic>{
      ...row,
      'notes': [
        for (final note in existing)
          if (note is Map && note['id'] == noteId)
            <String, dynamic>{
              ...Map<String, dynamic>.from(note),
              if (text != null) 'text': text.trim(),
              if (archived != null) 'archived': archived,
              'updatedAt': stamp,
            }
          else
            note,
      ],
      'updatedAt': stamp,
    };
    final errors = validate([changed]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return changed;
  }

  static List<String> incompletePrerequisites(
      String id,
      List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> links,
      List<Map<String, dynamic>> progress,
      {Set<String> locallyAssessedSkillIds = const <String>{}}) {
    final required = <String>{};
    final queue = [id];
    while (queue.isNotEmpty) {
      final next = queue.removeLast();
      for (final link in links.where((l) => l['afterId'] == next)) {
        final before = link['beforeId'].toString();
        if (required.add(before)) queue.add(before);
      }
    }
    return required.where((rid) {
      final node = nodes.where((n) => n['id'] == rid).firstOrNull;
      if (node == null || !AcademyCurriculum.isVisible(rid, nodes)) return true;
      if (node['type'] == 'skill') {
        return !locallyAssessedSkillIds.contains(rid);
      }
      return node['type'] != 'lesson' ||
          !progress.any((p) => p['id'] == rid && p['status'] == 2);
    }).toList();
  }
}
