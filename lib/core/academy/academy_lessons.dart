/// Lesson-only rules (item 08 of the academy section): teacher instructions,
/// mastery mark, activities, linked assessment reference and content version.
/// Pure functions; the caller commits results through the checked path.
class AcademyLessons {
  static const maxTeacherInstructions = 2000;
  static const maxActivities = 10;
  static const maxActivityLength = 120;
  static const maxAssessmentRef = 80;

  /// Keeps well-formed, non-empty activity lines, up to the limit.
  static List<String> cleanActivities(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final value in raw) {
      if (value is! String) continue;
      final text = value.trim();
      if (text.isEmpty || text.length > maxActivityLength) continue;
      out.add(text);
      if (out.length == maxActivities) break;
    }
    return out;
  }

  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'lesson') return const [];
    final id = node['id'];
    final issues = <String>[];
    final teacher = node['teacherInstructions'];
    if (teacher != null &&
        (teacher is! String || teacher.length > maxTeacherInstructions)) {
      issues.add('تعليمات المعلم تتجاوز الحد أو ليست نصاً: $id');
    }
    final mastery = node['masteryPercent'];
    if (mastery != null && (mastery is! int || mastery < 1 || mastery > 100)) {
      issues.add('علامة الإتقان يجب أن تكون بين 1 و100: $id');
    }
    final activities = node['activities'];
    if (activities != null &&
        (activities is! List ||
            cleanActivities(activities).length != activities.length)) {
      issues.add(
          'الأنشطة غير صالحة (حتى $maxActivities نشاطاً، وكل نشاط حتى $maxActivityLength حرفاً): $id');
    }
    final assessment = node['linkedAssessmentId'];
    if (assessment != null &&
        (assessment is! String ||
            assessment.trim().length > maxAssessmentRef)) {
      issues.add('معرّف التقييم المرتبط غير صالح: $id');
    }
    final version = node['contentVersion'];
    if (version != null && (version is! int || version < 1)) {
      issues.add('نسخة المحتوى غير صالحة: $id');
    }
    if (!validVideoUrl(node['videoUrl'])) {
      issues.add(
          'رابط الفيديو يجب أن يكون https ولا يتجاوز $maxVideoUrl حرفاً بلا مسافات: $id');
    }
    return issues;
  }

  /// Lesson video: an https link with no spaces, up to [maxVideoUrl] characters.
  /// Null, or a blank string, means the lesson has no video.
  static const maxVideoUrl = 500;

  /// The cleaned link, or null when there is no link or it is not allowed.
  static String? cleanVideoUrl(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    if (value.isEmpty ||
        value.length > maxVideoUrl ||
        value.contains(RegExp(r'\s'))) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return value;
  }

  /// True when the value is absent, blank, or an allowed link.
  static bool validVideoUrl(Object? raw) =>
      raw == null ||
      (raw is String && (raw.trim().isEmpty || cleanVideoUrl(raw) != null));

  /// A lesson cannot be published without a mastery mark.
  static List<String> publishIssues(Map<String, dynamic> node) {
    if (node['type'] != 'lesson') return const [];
    final mastery = node['masteryPercent'];
    return mastery is int && mastery >= 1 && mastery <= 100
        ? const []
        : const ['حدد علامة الإتقان للدرس (1–100) قبل النشر'];
  }

  static const _versionFields = [
    'title',
    'body',
    'outcome',
    'durationMinutes',
    'durationSeconds',
    'activities',
    'teacherInstructions',
    'videoUrl',
  ];

  /// The content version rises by one when learner-facing content changes.
  /// A new lesson starts at 1. Other types pass through unchanged.
  static Map<String, dynamic> stampVersion(
      Map<String, dynamic>? old, Map<String, dynamic> next) {
    if (next['type'] != 'lesson') return next;
    if (old == null) return {...next, 'contentVersion': 1};
    final base =
        old['contentVersion'] is int ? old['contentVersion'] as int : 1;
    final changed = _versionFields.any((f) => '${old[f]}' != '${next[f]}');
    return {...next, 'contentVersion': changed ? base + 1 : base};
  }

  /// The top-most field (sector) above a node, or null when it has none.
  static String? fieldOf(String id, Map<String, Map<String, dynamic>> byId) {
    final seen = <String>{};
    String? current = id;
    String? field;
    while (current != null && seen.add(current)) {
      final node = byId[current];
      if (node == null) break;
      if (node['type'] == 'field') field = current;
      current = node['parentId']?.toString();
    }
    return field;
  }

  /// Duration bands: short up to 15 minutes, medium 16 to 45, long above 45.
  static bool inDurationSecondsBand(int seconds, String band) {
    if (seconds <= 0) return false;
    return switch (band) {
      'short' => seconds <= 15 * 60,
      'medium' => seconds > 15 * 60 && seconds <= 45 * 60,
      'long' => seconds > 45 * 60,
      _ => false,
    };
  }

  static bool inDurationBand(Object? minutes, String band) {
    if (minutes is! int) return false;
    return switch (band) {
      'short' => minutes <= 15,
      'medium' => minutes >= 16 && minutes <= 45,
      'long' => minutes > 45,
      _ => true,
    };
  }

  /// What a learner may see about a lesson. Teacher instructions are never
  /// included, and an invalid mastery mark or activity list is left out
  /// rather than shown.
  static Map<String, dynamic> learnerView(Map<String, dynamic> node) {
    final mastery = node['masteryPercent'];
    final version = node['contentVersion'];
    final assessment = node['linkedAssessmentId'];
    return {
      'activities': cleanActivities(node['activities']),
      'masteryPercent':
          mastery is int && mastery >= 1 && mastery <= 100 ? mastery : null,
      'linkedAssessmentId': assessment is String && assessment.trim().isNotEmpty
          ? assessment.trim()
          : null,
      'contentVersion': version is int && version >= 1 ? version : 1,
      'videoUrl': cleanVideoUrl(node['videoUrl']),
    };
  }

  /// Types that carry an author and a level.
  static const metaTypes = {'lesson', 'skill', 'unit', 'course'};
  static const maxAuthor = 80;
  static const levels = {'beginner', 'intermediate', 'advanced'};
  static const levelLabels = {
    '': 'غير محدد',
    'beginner': 'مبتدئ',
    'intermediate': 'متوسط',
    'advanced': 'متقدم',
  };

  static String levelLabel(Object? level) =>
      levelLabels[level?.toString() ?? ''] ?? 'غير محدد';

  static List<String> metaIssues(Map<String, dynamic> node) {
    if (!metaTypes.contains(node['type'])) return const [];
    final id = node['id'];
    final issues = <String>[];
    final author = node['author'];
    if (author != null &&
        (author is! String || author.trim().length > maxAuthor)) {
      issues.add('المؤلف غير صالح: $id');
    }
    final level = node['level'];
    if (level != null &&
        level != '' &&
        (level is! String || !levels.contains(level))) {
      issues.add('المستوى غير صالح: $id');
    }
    final skill = node['linkedSkillId'];
    if (skill != null && skill is! String) {
      issues.add('المهارة المرتبطة غير صالحة: $id');
    }
    return issues;
  }

  /// A lesson may point only at a live skill of the same curriculum.
  static List<String> linkIssues(
      Map<String, dynamic> item, List<Map<String, dynamic>> nodes) {
    final skill = item['linkedSkillId'];
    if (item['type'] != 'lesson' || skill == null) return const [];
    final target = nodes.where((n) => n['id'] == skill).firstOrNull;
    if (target == null ||
        target['type'] != 'skill' ||
        target['archived'] == true) {
      return ['المهارة المرتبطة غير موجودة أو ليست مهارة حية: ${item['id']}'];
    }
    return const [];
  }
}
