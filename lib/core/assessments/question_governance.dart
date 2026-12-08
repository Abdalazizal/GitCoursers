import 'objective_quiz.dart';

/// Publication rules for the local objective question bank (portfolio
/// system section_06_item_01 «بنك الأسئلة»).
///
/// A question moves draft → in_review → published. Publishing needs a valid
/// reference answer (the creator's `correctIndex`) and an explanation, and a
/// named human reviewer. Only published questions enter quizzes.
///
/// Questions saved before this lifecycle existed have no `status`. They were
/// already in use, so they stay published, but [qualityIssues] flags any of
/// them that lacks an explanation so a person can withdraw or complete it.
abstract final class QuestionGovernance {
  static const draft = 'draft', inReview = 'in_review', published = 'published';
  static const statuses = <String, String>{
    draft: 'مسودة',
    inReview: 'بانتظار المراجعة',
    published: 'منشور',
  };
  static const maxTags = 8, maxTagLength = 40, maxSource = 300;
  static const maxObjective = 300, maxHistory = 20;

  /// Fields whose change alters what a learner answers. Changing any of them
  /// on a published question sends it back to draft for a new review.
  static const contentFields = <String>[
    'prompt',
    'options',
    'correctIndex',
    'explanation'
  ];

  static const _allowed = <String, Set<String>>{
    draft: {inReview},
    inReview: {draft, published},
    published: {draft},
  };

  /// Whether the question predates the lifecycle (no stored status).
  static bool isLegacy(Map<String, dynamic> q) => !q.containsKey('status');

  static String statusOf(Map<String, dynamic> q) {
    final raw = q['status'];
    if (raw == null) return published;
    return statuses.containsKey(raw) ? raw as String : draft;
  }

  static bool isPublished(Map<String, dynamic> q) =>
      q['archived'] != true && statusOf(q) == published;

  /// Optional metadata checks; null when valid.
  static String? metadataIssue(Map<String, dynamic> q) {
    final status = q['status'];
    if (status != null && !statuses.containsKey(status)) {
      return 'حالة نشر السؤال غير صالحة';
    }
    final source = q['source'];
    if (source != null && (source is! String || source.length > maxSource)) {
      return 'مصدر السؤال غير صالح';
    }
    final objective = q['objective'];
    if (objective != null &&
        (objective is! String || objective.length > maxObjective)) {
      return 'هدف التعلم غير صالح';
    }
    final tags = q['tags'];
    if (tags != null &&
        (tags is! List ||
            tags.length > maxTags ||
            tags.any((t) =>
                t is! String ||
                t.trim().isEmpty ||
                t.trim() != t ||
                t.length > maxTagLength) ||
            tags.toSet().length != tags.length)) {
      return 'وسوم السؤال غير صالحة';
    }
    final version = q['version'];
    if (version != null && (version is! int || version < 1)) {
      return 'رقم نسخة السؤال غير صالح';
    }
    return null;
  }

  /// Comma or line separated tags, trimmed, de-duplicated and capped.
  static List<String> parseTags(String text) {
    final out = <String>[];
    for (final raw in text.split(RegExp(r'[,،\n]'))) {
      final tag = raw.trim();
      if (tag.isEmpty || tag.length > maxTagLength || out.contains(tag)) {
        continue;
      }
      out.add(tag);
      if (out.length == maxTags) break;
    }
    return out;
  }

  /// What blocks publishing. Empty means the question may be published.
  static List<String> publishIssues(Map<String, dynamic> q) {
    final issues = <String>[];
    final structural = ObjectiveQuiz.validate(q) ?? metadataIssue(q);
    if (structural != null) issues.add(structural);
    if ((q['explanation']?.toString().trim() ?? '').isEmpty) {
      issues.add('اكتب تفسيرًا للإجابة المرجعية قبل النشر');
    }
    if (q['archived'] == true) issues.add('السؤال مؤرشف');
    return issues;
  }

  /// Advisory review list (does not block anything by itself).
  static List<String> qualityIssues(
      Map<String, dynamic> q, List<Map<String, dynamic>> bank) {
    final issues = <String>[];
    if ((q['explanation']?.toString().trim() ?? '').isEmpty) {
      issues.add(isLegacy(q) && statusOf(q) == published
          ? 'منشور سابقًا بلا تفسير؛ أكمله أو أعده إلى المسودة'
          : 'بلا تفسير للإجابة');
    }
    if ((q['subject']?.toString().trim() ?? '').isEmpty) {
      issues.add('بلا مادة أو مجال');
    }
    if (q['difficulty'] == null) issues.add('مستوى الصعوبة غير محدد');
    if ((q['source']?.toString().trim() ?? '').isEmpty) {
      issues.add('مصدر السؤال غير مذكور');
    }
    final mine = _normal(q['prompt']);
    if (mine.isNotEmpty &&
        bank.any((other) =>
            other['id'] != q['id'] &&
            other['archived'] != true &&
            _normal(other['prompt']) == mine)) {
      issues.add('نص مطابق لسؤال آخر نشط');
    }
    return issues;
  }

  static String _normal(Object? text) => (text?.toString() ?? '')
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[ً-ْ]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Applies an edit made in the editor to [original] (null for a new
  /// question). New questions start as drafts. Editing the content of a
  /// published or in-review question sends it back to draft. Every saved
  /// change increments `version`; a level change is added to
  /// `difficultyHistory` so the bank keeps its calibration record.
  static Map<String, dynamic> applyEdit(
      Map<String, dynamic>? original, Map<String, dynamic> candidate,
      {required DateTime now}) {
    final at = now.toUtc().toIso8601String();
    if (original == null) {
      return {...candidate, 'status': draft, 'version': 1, 'updatedAt': at};
    }
    final contentChanged = contentFields
        .any((field) => _encode(original[field]) != _encode(candidate[field]));
    final status = statusOf(original);
    final next = <String, dynamic>{
      ...original,
      ...candidate,
      'status': contentChanged && status != draft ? draft : status,
      'version': ((original['version'] as int?) ?? 1) + 1,
      'updatedAt': at,
    };
    if (contentChanged && status != draft) {
      next.remove('reviewedBy');
      next.remove('publishedAt');
    }
    final before = QuestionLevels.of(original);
    final after = QuestionLevels.of(candidate);
    if (before != after) {
      final history = [
        for (final row in (original['difficultyHistory'] as List? ?? const []))
          if (row is Map) Map<String, dynamic>.from(row),
        {'from': before ?? 0, 'to': after ?? 0, 'at': at},
      ];
      next['difficultyHistory'] = history.length > maxHistory
          ? history.sublist(history.length - maxHistory)
          : history;
    }
    if (after == null) next.remove('difficulty');
    return next;
  }

  static String _encode(Object? value) =>
      value is List ? value.join('\u0001') : (value?.toString() ?? '');

  /// Moves a question along the lifecycle. Submitting and publishing both
  /// require [publishIssues] to be empty, and publishing requires a named
  /// reviewer. Throws [StateError] for a transition that is not allowed.
  static Map<String, dynamic> transition(Map<String, dynamic> q, String to,
      {required DateTime now, String reviewer = '', String note = ''}) {
    final from = statusOf(q);
    if (q['archived'] == true) {
      throw StateError('لا يمكن تغيير حالة سؤال مؤرشف');
    }
    if (_allowed[from]?.contains(to) != true) {
      throw StateError(
          'انتقال غير مسموح: ${statuses[from]} ← ${statuses[to] ?? to}');
    }
    if (to == inReview || to == published) {
      final issues = publishIssues(q);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    }
    final name = reviewer.trim();
    if (to == published && name.isEmpty) {
      throw const FormatException('اكتب اسم المراجع الذي اعتمد السؤال');
    }
    final cleanNote = note.trim();
    if (from == inReview && to == draft && cleanNote.isEmpty) {
      throw const FormatException('اكتب سبب إعادة السؤال إلى المسودة');
    }
    final at = now.toUtc().toIso8601String();
    final log = [
      for (final row in (q['reviewLog'] as List? ?? const []))
        if (row is Map) Map<String, dynamic>.from(row),
      {
        'from': from,
        'to': to,
        'at': at,
        if (name.isNotEmpty) 'by': name,
        if (cleanNote.isNotEmpty) 'note': cleanNote,
      }
    ];
    return {
      ...q,
      'status': to,
      'updatedAt': at,
      if (to == published) 'reviewedBy': name,
      if (to == published) 'publishedAt': at,
      'reviewLog':
          log.length > maxHistory ? log.sublist(log.length - maxHistory) : log,
    };
  }

  static Map<String, int> counts(List<Map<String, dynamic>> bank) {
    final out = {for (final s in statuses.keys) s: 0, 'archived': 0};
    for (final q in bank) {
      if (q['archived'] == true) {
        out['archived'] = out['archived']! + 1;
      } else {
        final s = statusOf(q);
        out[s] = out[s]! + 1;
      }
    }
    return out;
  }
}

/// Difficulty level of a question: 1 easy, 2 medium, 3 hard; null when unset.
abstract final class QuestionLevels {
  static int? of(Map<String, dynamic> q) {
    final value = q['difficulty'];
    return value is int && value >= 1 && value <= 3 ? value : null;
  }
}
