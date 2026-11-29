/// Code editor drafts for section 05 (default decision: write-only, never
/// executed). Each save increments a revision so stale edits can be detected.
class CodeDraft {
  static const maxChars = 50000;
  static const languages = <String>{
    'dart',
    'python',
    'javascript',
    'html',
    'sql',
    'text'
  };

  static Map<String, dynamic> create({
    required String id,
    required String language,
    required String text,
    required DateTime at,
  }) {
    final cleanId = id.trim();
    if (cleanId.isEmpty) throw const FormatException('معرّف المسودة مطلوب');
    _validate(language, text);
    return {
      'id': cleanId,
      'language': language,
      'text': text,
      'revision': 1,
      'updatedAt': at.toUtc().toIso8601String(),
    };
  }

  /// Returns a new draft with the next revision. [expectedRevision] guards
  /// against overwriting an edit made in another view.
  static Map<String, dynamic> save(Map<String, dynamic> draft, String text,
      {required int expectedRevision, required DateTime at}) {
    if (draft['revision'] != expectedRevision) {
      throw StateError('تغيرت المسودة في مكان آخر؛ أعد تحميلها أولاً');
    }
    _validate(draft['language'] as String? ?? '', text);
    return {
      ...draft,
      'text': text,
      'revision': expectedRevision + 1,
      'updatedAt': at.toUtc().toIso8601String(),
    };
  }

  static void _validate(String language, String text) {
    if (!languages.contains(language)) {
      throw const FormatException('لغة غير مدعومة');
    }
    if (text.length > maxChars) {
      throw const FormatException('المسودة تتجاوز الحد المسموح');
    }
  }
}
