import 'dart:math';

import 'objective_quiz.dart';

/// Practice modes built on the local objective question bank and its graded
/// attempts (`ObjectiveQuiz`). Everything here is pure: it selects questions
/// and summarises stored attempts, it never grades or writes.
enum QuizPracticeMode {
  /// A random subset of the bank, optionally by subject and difficulty.
  random,

  /// Practice by difficulty level, with accuracy per level.
  difficulty,

  /// Analysis of the mistakes recorded in saved attempts.
  mistakes,

  /// Retake the questions answered wrongly.
  retry,
}

/// Retry scopes for [QuizPractice.retrySet].
enum RetryScope {
  /// Questions missed in the most recent attempt.
  lastAttempt,

  /// Questions whose most recent recorded answer, in any attempt, was wrong.
  stillWrong,
}

/// Accuracy counters.
class PracticeTally {
  PracticeTally([this.answered = 0, this.correct = 0]);
  int answered, correct;
  int get wrong => answered - correct;

  /// Rounded percentage, or null before any answer.
  int? get percent => answered == 0 ? null : (100 * correct / answered).round();
}

/// One question's history across attempts.
class QuestionHistory {
  QuestionHistory(this.questionId);
  final String questionId;
  final PracticeTally tally = PracticeTally();

  /// Whether the most recent recorded answer was correct.
  bool? lastCorrect;
  String prompt = '';
  String subject = '';
  String correctAnswer = '';
  String explanation = '';
}

/// Mistake analysis across saved attempts.
class MistakeReport {
  MistakeReport(
      {required this.attemptsAnalysed,
      required this.legacyAttempts,
      required this.questions,
      required this.bySubject,
      required this.byDifficulty});
  final int attemptsAnalysed;

  /// Older attempts without per-question evidence: only their misses count.
  final int legacyAttempts;

  /// Questions with at least one wrong answer, most missed first.
  final List<QuestionHistory> questions;
  final Map<String, PracticeTally> bySubject;

  /// Keyed by difficulty level (1–3), or 0 for questions without a level.
  final Map<int, PracticeTally> byDifficulty;
}

abstract final class QuizPractice {
  static const easy = 1, medium = 2, hard = 3;
  static const levels = <int, String>{
    easy: 'سهل',
    medium: 'متوسط',
    hard: 'صعب',
  };
  static const maxRandomCount = 200;

  /// Difficulty level of a question (1–3), or null when not set.
  static int? difficultyOf(Map<String, dynamic> question) {
    final value = question['difficulty'];
    return value is int && levels.containsKey(value) ? value : null;
  }

  static String levelLabel(int? level) =>
      level == null || level == 0 ? 'غير محدد' : levels[level] ?? 'غير محدد';

  /// Active, structurally valid questions: the pool every mode draws from.
  static List<Map<String, dynamic>> active(List<Map<String, dynamic>> bank) => [
        for (final q in bank)
          if (q['archived'] != true && ObjectiveQuiz.validate(q) == null) q
      ];

  static List<String> subjects(List<Map<String, dynamic>> bank) {
    final out = <String>{
      for (final q in active(bank)) _subject(q),
    }.toList()
      ..sort();
    return out;
  }

  static String _subject(Map<String, dynamic> q) {
    final s = q['subject']?.toString().trim() ?? '';
    return s.isEmpty ? 'غير مصنف' : s;
  }

  /// Count of active questions per difficulty (0 = not set).
  static Map<int, int> levelCounts(List<Map<String, dynamic>> bank) {
    final out = <int, int>{0: 0, easy: 0, medium: 0, hard: 0};
    for (final q in active(bank)) {
      final level = difficultyOf(q) ?? 0;
      out[level] = out[level]! + 1;
    }
    return out;
  }

  /// Questions matching the filters, in bank order.
  static List<Map<String, dynamic>> filter(List<Map<String, dynamic>> pool,
          {String? subject, int? difficulty}) =>
      [
        for (final q in pool)
          if ((subject == null || _subject(q) == subject) &&
              (difficulty == null || (difficultyOf(q) ?? 0) == difficulty))
            q
      ];

  /// A random subset of at most [count] questions, in random order. The
  /// question content is unchanged, so grading is identical to a full test.
  static List<Map<String, dynamic>> pickRandom(List<Map<String, dynamic>> pool,
      {required int count, required Random random}) {
    if (count <= 0) throw RangeError.range(count, 1, maxRandomCount, 'count');
    final copy = [...pool]..shuffle(random);
    return copy.take(min(count, maxRandomCount)).toList();
  }

  /// Mistake analysis of [attempts] (newest first, as stored). Subjects and
  /// prompts come from the attempt itself so deleted questions still count;
  /// difficulty comes from the current bank.
  static MistakeReport analyse(
      List<Map<String, dynamic>> attempts, List<Map<String, dynamic>> bank) {
    final byId = {for (final q in bank) q['id'].toString(): q};
    final history = <String, QuestionHistory>{};
    final bySubject = <String, PracticeTally>{};
    final byDifficulty = <int, PracticeTally>{};
    var analysed = 0, legacy = 0;
    // Oldest first, so the last write wins for `lastCorrect`.
    for (final attempt in attempts.reversed) {
      if (attempt['grading'] != 'objective_auto') continue;
      analysed++;
      final missed = <String, Map>{
        for (final m in (attempt['missed'] as List? ?? const []))
          if (m is Map) m['questionId'].toString(): m
      };
      final evidence = attempt['questionEvidence'];
      final rows = <(String, bool)>[];
      if (evidence is List) {
        for (final row in evidence) {
          if (row is Map && row['questionId'] is String) {
            rows.add((row['questionId'] as String, row['correct'] == true));
          }
        }
      } else {
        legacy++;
        rows.addAll(missed.keys.map((id) => (id, false)));
      }
      for (final (id, correct) in rows) {
        final question = byId[id];
        final miss = missed[id];
        final h = history.putIfAbsent(id, () => QuestionHistory(id));
        h.tally.answered++;
        if (correct) h.tally.correct++;
        h.lastCorrect = correct;
        h.prompt = question?['prompt']?.toString() ??
            miss?['question']?.toString() ??
            h.prompt;
        h.subject = question != null
            ? _subject(question)
            : (miss?['subject']?.toString() ?? h.subject);
        if (miss != null) {
          h.correctAnswer = miss['correctAnswer']?.toString() ?? '';
          h.explanation = miss['explanation']?.toString() ?? '';
        }
        final subject = h.subject.isEmpty ? 'غير مصنف' : h.subject;
        final s = bySubject.putIfAbsent(subject, PracticeTally.new);
        s.answered++;
        if (correct) s.correct++;
        final level = question == null ? 0 : difficultyOf(question) ?? 0;
        final d = byDifficulty.putIfAbsent(level, PracticeTally.new);
        d.answered++;
        if (correct) d.correct++;
      }
    }
    final wrong = history.values.where((h) => h.tally.wrong > 0).toList()
      ..sort((a, b) {
        final byWrong = b.tally.wrong.compareTo(a.tally.wrong);
        if (byWrong != 0) return byWrong;
        final byRate = (a.tally.percent ?? 0).compareTo(b.tally.percent ?? 0);
        return byRate != 0 ? byRate : a.questionId.compareTo(b.questionId);
      });
    return MistakeReport(
        attemptsAnalysed: analysed,
        legacyAttempts: legacy,
        questions: wrong,
        bySubject: bySubject,
        byDifficulty: byDifficulty);
  }

  /// Ids of the questions to retake for [scope]; only questions still active
  /// in the bank are returned, in bank order.
  static Set<String> retrySet(List<Map<String, dynamic>> attempts,
      List<Map<String, dynamic>> bank, RetryScope scope) {
    final Set<String> wanted;
    switch (scope) {
      case RetryScope.lastAttempt:
        final last =
            attempts.where((a) => a['grading'] == 'objective_auto').firstOrNull;
        wanted = {
          for (final m in (last?['missed'] as List? ?? const []))
            if (m is Map) m['questionId'].toString()
        };
      case RetryScope.stillWrong:
        wanted = {
          for (final h in analyse(attempts, bank).questions)
            if (h.lastCorrect == false) h.questionId
        };
    }
    return {
      for (final q in active(bank))
        if (wanted.contains(q['id'].toString())) q['id'].toString()
    };
  }
}
