import 'objective_quiz.dart';
import 'question_governance.dart';

/// Attempt policy for local objective quizzes (portfolio system
/// section_06_item_02 «الاختبارات القصيرة»).
class QuizPolicy {
  const QuizPolicy(
      {this.resumeHours = 24,
      this.timeLimitMinutes = 0,
      this.instantFeedback = false,
      this.maxAttemptsPerDay = 0});

  static const key = 'objective_quiz_policy_v1';
  static const resumeChoices = <int>[0, 1, 6, 24, 72];
  static const timeChoices = <int>[0, 5, 10, 15, 20, 30, 45, 60, 90];
  static const attemptChoices = <int>[0, 1, 2, 3, 5, 10];

  /// Hours an interrupted attempt may be resumed; 0 means never resumed.
  final int resumeHours;

  /// Minutes for the whole attempt; 0 means no time limit.
  final int timeLimitMinutes;

  /// Show right/wrong and the explanation after each answer, then lock it.
  final bool instantFeedback;

  /// Graded attempts allowed per calendar day; 0 means unlimited.
  final int maxAttemptsPerDay;

  static QuizPolicy fromRow(Map<String, dynamic>? row) {
    int pick(Object? value, List<int> choices, int fallback) =>
        value is int && choices.contains(value) ? value : fallback;
    if (row == null) return const QuizPolicy();
    return QuizPolicy(
        resumeHours: pick(row['resumeHours'], resumeChoices, 24),
        timeLimitMinutes: pick(row['timeLimitMinutes'], timeChoices, 0),
        instantFeedback: row['instantFeedback'] == true,
        maxAttemptsPerDay: pick(row['maxAttemptsPerDay'], attemptChoices, 0));
  }

  Map<String, dynamic> toRow() => {
        'id': 'policy',
        'resumeHours': resumeHours,
        'timeLimitMinutes': timeLimitMinutes,
        'instantFeedback': instantFeedback,
        'maxAttemptsPerDay': maxAttemptsPerDay,
      };

  QuizPolicy copyWith(
          {int? resumeHours,
          int? timeLimitMinutes,
          bool? instantFeedback,
          int? maxAttemptsPerDay}) =>
      QuizPolicy(
          resumeHours: resumeHours ?? this.resumeHours,
          timeLimitMinutes: timeLimitMinutes ?? this.timeLimitMinutes,
          instantFeedback: instantFeedback ?? this.instantFeedback,
          maxAttemptsPerDay: maxAttemptsPerDay ?? this.maxAttemptsPerDay);

  /// Null when a new graded attempt is allowed now, else the reason.
  String? retakeBlocked(List<Map<String, dynamic>> attempts, DateTime now) {
    if (maxAttemptsPerDay == 0) return null;
    final local = now.toLocal();
    final today = attempts.where((a) {
      final at =
          DateTime.tryParse(a['completedAt']?.toString() ?? '')?.toLocal();
      return at != null &&
          at.year == local.year &&
          at.month == local.month &&
          at.day == local.day;
    }).length;
    return today >= maxAttemptsPerDay
        ? 'بلغت حد المحاولات اليومي ($maxAttemptsPerDay) حسب سياسة الاختبارات.'
        : null;
  }
}

/// The running attempt, saved after every answer so that closing the app,
/// losing power or navigating away does not lose it.
abstract final class QuizSession {
  static const key = 'objective_quiz_session_v1';

  static Map<String, dynamic> start(
      {required List<Map<String, dynamic>> questions,
      required QuizPolicy policy,
      required DateTime now,
      String? mode,
      String trackId = '',
      Map<String, dynamic>? selection}) {
    final at = now.toUtc().toIso8601String();
    return {
      'id': 'session_${now.microsecondsSinceEpoch}',
      'startedAt': at,
      'savedAt': at,
      if (mode != null) 'mode': mode,
      'trackId': trackId,
      'questionIds': [for (final q in questions) q['id'].toString()],
      'questionVersions': {
        for (final q in questions)
          q['id'].toString(): q['updatedAt']?.toString() ?? '',
      },
      'answers': List<int?>.filled(questions.length, null),
      'locked': <int>[],
      'position': 0,
      'timeLimitMinutes': policy.timeLimitMinutes,
      'instantFeedback': policy.instantFeedback,
      if (selection != null) 'selection': selection,
    };
  }

  /// Records an answer. A locked answer (feedback already shown) or an
  /// answer after the deadline is refused.
  static Map<String, dynamic> answer(
      Map<String, dynamic> session, int index, int choice,
      {required DateTime now}) {
    final answers = List<int?>.from(session['answers'] as List);
    final locked = {...(session['locked'] as List? ?? const []).cast<int>()};
    if (index < 0 || index >= answers.length || choice < 0 || choice > 3) {
      throw RangeError('إجابة خارج نطاق المحاولة');
    }
    if (locked.contains(index)) {
      throw StateError('ظهرت التغذية الفورية لهذا السؤال فلا تُغيَّر إجابته');
    }
    if (timeLeft(session, now) == Duration.zero) {
      throw StateError('انتهى زمن المحاولة');
    }
    answers[index] = choice;
    if (session['instantFeedback'] == true) locked.add(index);
    return {
      ...session,
      'answers': answers,
      'locked': locked.toList()..sort(),
      'position': index,
      'savedAt': now.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic> move(Map<String, dynamic> session, int position,
          {required DateTime now}) =>
      {
        ...session,
        'position':
            position.clamp(0, (session['questionIds'] as List).length - 1),
        'savedAt': now.toUtc().toIso8601String(),
      };

  static List<int?> answers(Map<String, dynamic> session) =>
      List<int?>.from(session['answers'] as List);

  static bool isLocked(Map<String, dynamic> session, int index) =>
      (session['locked'] as List? ?? const []).contains(index);

  /// Remaining time, null without a limit, Duration.zero when it ran out.
  static Duration? timeLeft(Map<String, dynamic> session, DateTime now) {
    final minutes = session['timeLimitMinutes'];
    if (minutes is! int || minutes <= 0) return null;
    final started = DateTime.tryParse(session['startedAt']?.toString() ?? '');
    if (started == null) return Duration.zero;
    final left = started.add(Duration(minutes: minutes)).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Why a saved attempt cannot be resumed, or null when it can. The saved
  /// questions must still be published with the same version, otherwise the
  /// learner would answer different questions from those that were started.
  static String? resumeIssue(Map<String, dynamic> session,
      List<Map<String, dynamic>> bank, QuizPolicy policy, DateTime now) {
    final saved = DateTime.tryParse(session['savedAt']?.toString() ?? '');
    final ids = session['questionIds'];
    final answers = session['answers'];
    if (saved == null ||
        ids is! List ||
        answers is! List ||
        ids.isEmpty ||
        ids.length != answers.length) {
      return 'سجل المحاولة المحفوظة تالف.';
    }
    if (policy.resumeHours == 0) {
      return 'سياسة الاختبارات لا تسمح باستئناف المحاولات المنقطعة.';
    }
    if (now.difference(saved) > Duration(hours: policy.resumeHours)) {
      return 'انتهت مهلة الاستئناف (${policy.resumeHours} ساعة) حسب السياسة.';
    }
    final versions = Map<String, dynamic>.from(
        session['questionVersions'] as Map? ?? const {});
    final byId = {for (final q in bank) q['id'].toString(): q};
    for (final id in ids) {
      final q = byId[id];
      if (q == null ||
          !QuestionGovernance.isPublished(q) ||
          ObjectiveQuiz.validate(q) != null) {
        return 'أحد أسئلة المحاولة لم يعد منشورًا.';
      }
      if ((q['updatedAt']?.toString() ?? '') != versions[id]) {
        return 'عُدّل أحد أسئلة المحاولة بعد بدئها.';
      }
    }
    return null;
  }

  /// The saved questions, in the saved order.
  static List<Map<String, dynamic>> questions(
      Map<String, dynamic> session, List<Map<String, dynamic>> bank) {
    final byId = {for (final q in bank) q['id'].toString(): q};
    return [
      for (final id in (session['questionIds'] as List))
        Map<String, dynamic>.from(byId[id]!)
    ];
  }

  /// Answers for grading: unanswered questions count as wrong only when the
  /// time limit ended the attempt.
  static List<int> gradingAnswers(Map<String, dynamic> session,
      {required bool timeUp}) {
    final out = <int>[];
    for (final value in answers(session)) {
      if (value == null) {
        if (!timeUp) throw StateError('أجب عن جميع الأسئلة قبل اعتماد النتيجة');
        out.add(ObjectiveQuiz.unanswered);
      } else {
        out.add(value);
      }
    }
    return out;
  }
}
