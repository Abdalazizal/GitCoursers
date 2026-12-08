/// Pure rules for section 05 challenges («التحديات»): a scenario, hints shown one
/// at a time, a suggested time (guidance only, never enforced), acceptance tests
/// the learner ticks by hand, and an explanation of what is still open. Nothing
/// here passes or grades a solution: the final state is always human review.
class LabChallenge {
  const LabChallenge({
    required this.id,
    required this.title,
    required this.scenario,
    required this.level,
    required this.hints,
    required this.timeLimitMinutes,
    required this.acceptanceTests,
    this.lessonId = '',
    this.skillId = '',
    this.rubric = const [],
    this.sample = true,
  });

  final String id;
  final String title;
  final String scenario;
  final String level;
  final List<String> hints;
  final int timeLimitMinutes;
  final List<String> acceptanceTests;

  /// Lesson and skill this challenge practises (empty for samples).
  final String lessonId;
  final String skillId;

  /// Grading criteria: {id, title, points}. Empty: derived from the tests.
  final List<Map<String, dynamic>> rubric;

  /// Built-in sample shipped with the app, as opposed to an authored one.
  final bool sample;
}

class ChallengeExplanation {
  const ChallengeExplanation({
    required this.met,
    required this.total,
    required this.unmet,
    required this.text,
  });

  final int met;
  final int total;
  final List<String> unmet;
  final String text;
}

class LabChallenges {
  static const levels = <String, String>{
    'beginner': 'مبتدئ',
    'intermediate': 'متوسط',
    'advanced': 'متقدم',
  };
  static const maxHints = 5;
  static const maxTests = 10;
  static const maxMinutes = 180;

  /// Returns the list of problems; an empty list means the challenge is valid.
  static List<String> validate(LabChallenge c) {
    final issues = <String>[];
    if (c.id.trim().isEmpty) issues.add('تحدٍّ بلا معرف');
    if (c.title.trim().isEmpty) issues.add('عنوان التحدي فارغ');
    if (c.scenario.trim().isEmpty) issues.add('سيناريو التحدي فارغ');
    if (!levels.containsKey(c.level)) issues.add('مستوى غير معروف');
    if (c.hints.length > maxHints) issues.add('عدد التلميحات يتجاوز $maxHints');
    if (c.timeLimitMinutes < 1 || c.timeLimitMinutes > maxMinutes) {
      issues.add('الوقت المقترح خارج المدى');
    }
    if (c.acceptanceTests.isEmpty || c.acceptanceTests.length > maxTests) {
      issues.add('عدد اختبارات القبول غير صالح');
    }
    if (c.acceptanceTests.any((t) => t.trim().isEmpty)) {
      issues.add('اختبار قبول فارغ');
    }
    return issues;
  }

  /// Folds Arabic text for search: removes harakat and tatweel-free marks,
  /// unifies alef forms, maps ة to ه and ى to ي, lowercases, collapses spaces.
  static String normalizeAr(String raw) {
    final noMarks = raw.replaceAll(RegExp('[ً-ٰٟ]'), '');
    final folded = noMarks
        .replaceAll(RegExp('[إأآ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .toLowerCase();
    return folded.trim().split(RegExp(r'\s+')).join(' ');
  }

  /// Filters by level (null means any) and by a folded query over title and scenario.
  static List<LabChallenge> filter(List<LabChallenge> all,
      {String? level, String query = ''}) {
    final q = normalizeAr(query);
    return [
      for (final c in all)
        if ((level == null || c.level == level) &&
            (q.isEmpty || normalizeAr('${c.title} ${c.scenario}').contains(q)))
          c,
    ];
  }

  /// The next hint to reveal, or null when all hints have been shown.
  static String? hintAt(LabChallenge c, int revealed) =>
      revealed >= 0 && revealed < c.hints.length ? c.hints[revealed] : null;

  /// Explains the self-check. Checked indices must exist; the text never claims
  /// the solution passed, because that is decided by a teacher.
  static ChallengeExplanation explain(LabChallenge c, Set<int> checked) {
    for (final i in checked) {
      if (i < 0 || i >= c.acceptanceTests.length) {
        throw const FormatException('اختبار قبول غير موجود');
      }
    }
    final total = c.acceptanceTests.length;
    final unmet = [
      for (var i = 0; i < total; i++)
        if (!checked.contains(i)) c.acceptanceTests[i],
    ];
    final met = total - unmet.length;
    final text = unmet.isEmpty
        ? 'تحققت كل اختبارات القبول ($total) بالفحص الذاتي. الحل بانتظار مراجعة المعلم، ولا يُعد مقبولاً قبل المراجعة.'
        : 'تحقق $met من $total. لم يُثبت بعد: ${unmet.join('، ')}. الحل سيُرسل بحالته الحالية.';
    return ChallengeExplanation(
        met: met, total: total, unmet: unmet, text: text);
  }

  static const progressKey = 'labs_challenge_progress_v1';

  /// One saved row per challenge: which acceptance tests the learner ticked and
  /// how many hints were revealed. Stored locally only.
  static Map<String, dynamic> progressRow({
    required LabChallenge challenge,
    required Set<int> checked,
    required int revealed,
    required DateTime at,
  }) {
    for (final i in checked) {
      if (i < 0 || i >= challenge.acceptanceTests.length) {
        throw const FormatException('اختبار قبول غير موجود');
      }
    }
    if (revealed < 0 || revealed > challenge.hints.length) {
      throw const FormatException('عدد التلميحات غير صالح');
    }
    final sorted = checked.toList()..sort();
    return {
      'challengeId': challenge.id,
      'checked': sorted,
      'revealed': revealed,
      'at': at.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic>? progressFor(
      List<Map<String, dynamic>> rows, String challengeId) {
    for (final r in rows) {
      if (r['challengeId'] == challengeId) return Map<String, dynamic>.from(r);
    }
    return null;
  }

  /// Replaces the row of the same challenge, or appends it. Input is not mutated.
  static List<Map<String, dynamic>> saveProgress(
      List<Map<String, dynamic>> rows, Map<String, dynamic> row) {
    final copies = [for (final r in rows) Map<String, dynamic>.from(r)];
    final index =
        copies.indexWhere((r) => r['challengeId'] == row['challengeId']);
    if (index < 0) {
      copies.add(row);
    } else {
      copies[index] = row;
    }
    return copies;
  }
}
