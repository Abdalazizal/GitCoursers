import 'code_draft.dart';

/// Named solutions saved from the code editor («حفظ حلول»). Rows are stored
/// locally and never executed. Only the newest [maxRows] rows are kept.
class CodeSolutions {
  static const key = 'labs_solutions_v1';
  static const maxTitleChars = 80;
  static const maxRows = 100;

  static Map<String, dynamic> create({
    required String id,
    required String title,
    required String language,
    required String text,
    required DateTime at,
  }) {
    final cleanId = id.trim();
    final cleanTitle = title.trim();
    if (cleanId.isEmpty) throw const FormatException('معرّف الحل مطلوب');
    if (cleanTitle.isEmpty) throw const FormatException('أدخل عنوان الحل');
    if (cleanTitle.length > maxTitleChars) {
      throw const FormatException('عنوان الحل طويل');
    }
    if (!CodeDraft.languages.contains(language)) {
      throw const FormatException('لغة غير مدعومة');
    }
    if (text.trim().isEmpty) throw const FormatException('لا يمكن حفظ حل فارغ');
    if (text.length > CodeDraft.maxChars) {
      throw const FormatException('الحل يتجاوز الحد المسموح');
    }
    return {
      'id': cleanId,
      'title': cleanTitle,
      'language': language,
      'text': text,
      'revision': 1,
      'at': at.toUtc().toIso8601String(),
    };
  }

  /// Appends one solution without touching the input. Duplicate ids are refused.
  static List<Map<String, dynamic>> add(
      List<Map<String, dynamic>> existing, Map<String, dynamic> row) {
    if (existing.any((r) => r['id'] == row['id'])) {
      throw const FormatException('حل مكرر');
    }
    final next = [...existing.map((r) => Map<String, dynamic>.from(r)), row];
    return next.length > maxRows ? next.sublist(next.length - maxRows) : next;
  }

  /// Replaces the language and text of one solution and bumps its revision.
  /// The title and id stay the same. Input rows are not mutated.
  static List<Map<String, dynamic>> update(List<Map<String, dynamic>> existing,
      {required String id,
      required String language,
      required String text,
      required DateTime at}) {
    final index = existing.indexWhere((r) => r['id'] == id);
    if (index < 0) throw const FormatException('الحل غير موجود');
    final old = existing[index];
    final checked = create(
        id: id,
        title: old['title'] as String,
        language: language,
        text: text,
        at: at);
    final next = [for (final r in existing) Map<String, dynamic>.from(r)];
    next[index] = {
      ...checked,
      'revision': ((old['revision'] as int?) ?? 1) + 1
    };
    return next;
  }

  /// Copies of the rows, newest first, for display.
  static List<Map<String, dynamic>> newestFirst(
          List<Map<String, dynamic>> rows) =>
      [for (final r in rows.reversed) Map<String, dynamic>.from(r)];

  /// Marks one solution as archived instead of deleting it. Input is not mutated.
  static List<Map<String, dynamic>> archive(
      List<Map<String, dynamic>> existing, String id) {
    final index = existing.indexWhere((r) => r['id'] == id);
    if (index < 0) throw const FormatException('الحل غير موجود');
    final next = [for (final r in existing) Map<String, dynamic>.from(r)];
    next[index]['archived'] = true;
    return next;
  }

  /// Clears the archived flag of one solution. Input is not mutated.
  static List<Map<String, dynamic>> unarchive(
      List<Map<String, dynamic>> existing, String id) {
    final index = existing.indexWhere((r) => r['id'] == id);
    if (index < 0) throw const FormatException('الحل غير موجود');
    final next = [for (final r in existing) Map<String, dynamic>.from(r)];
    next[index]['archived'] = false;
    return next;
  }

  /// Permanently removes one solution. Only archived solutions can be removed,
  /// so an active one must first be archived. Input is not mutated.
  static List<Map<String, dynamic>> remove(
      List<Map<String, dynamic>> existing, String id) {
    final index = existing.indexWhere((r) => r['id'] == id);
    if (index < 0) throw const FormatException('الحل غير موجود');
    if (existing[index]['archived'] != true) {
      throw const FormatException('انقل الحل إلى الأرشيف قبل حذفه نهائياً');
    }
    return [
      for (var i = 0; i < existing.length; i++)
        if (i != index) Map<String, dynamic>.from(existing[i]),
    ];
  }

  static const backupKey = 'labs_solutions_backups_v1';
  static const maxBackups = 50;

  /// Removes a solution permanently and returns a copy for the backup list.
  /// A backup is never dropped silently: when the list holds [maxBackups] copies,
  /// the permanent delete is refused until one copy is restored.
  /// The backup is written by the caller BEFORE the rows, so a failed backup
  /// write leaves the solution in place. Input lists are not mutated.
  static ({List<Map<String, dynamic>> rows, List<Map<String, dynamic>> backups})
      removeWithBackup(List<Map<String, dynamic>> existing,
          List<Map<String, dynamic>> backups, String id,
          {required DateTime at}) {
    if (backups.length >= maxBackups) {
      throw const FormatException(
          'قائمة النسخ ممتلئة؛ استعد نسخة قبل حذف حل آخر');
    }
    final rows = remove(existing, id);
    final original = existing.firstWhere((r) => r['id'] == id);
    final copy = {
      ...Map<String, dynamic>.from(original),
      'backedUpAt': at.toUtc().toIso8601String()
    };
    return (
      rows: rows,
      backups: [...backups.map((b) => Map<String, dynamic>.from(b)), copy],
    );
  }

  /// Backups as copies, newest first, for display.
  static List<Map<String, dynamic>> backupsNewestFirst(
          List<Map<String, dynamic>> backups) =>
      [for (final b in backups.reversed) Map<String, dynamic>.from(b)];

  /// Restores one backup as an active solution and drops it from the backups.
  /// Refused when a solution with the same id already exists, so nothing is
  /// overwritten. Restored rows lose the backup timestamp. Inputs are not mutated.
  static ({List<Map<String, dynamic>> rows, List<Map<String, dynamic>> backups})
      restoreBackup(List<Map<String, dynamic>> rows,
          List<Map<String, dynamic>> backups, String id) {
    final index = backups.indexWhere((b) => b['id'] == id);
    if (index < 0) throw const FormatException('النسخة غير موجودة');
    if (rows.any((r) => r['id'] == id)) {
      throw const FormatException('يوجد حل بالمعرف نفسه، فلا يُستعاد فوقه');
    }
    final restored = Map<String, dynamic>.from(backups[index])
      ..remove('backedUpAt')
      ..['archived'] = false;
    return (
      rows: [...rows.map((r) => Map<String, dynamic>.from(r)), restored],
      backups: [
        for (var i = 0; i < backups.length; i++)
          if (i != index) Map<String, dynamic>.from(backups[i]),
      ],
    );
  }
}
