import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'objective_quiz.dart';
import 'question_governance.dart';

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
      required this.byDifficulty,
      this.levelsFromBank = 0});
  final int attemptsAnalysed;

  /// Answers whose level came from the current bank because the attempt was
  /// saved before levels were recorded with each answer.
  final int levelsFromBank;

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

  /// Published, structurally valid questions: the pool every mode draws
  /// from. Drafts and questions awaiting review never reach a learner.
  static List<Map<String, dynamic>> active(List<Map<String, dynamic>> bank) => [
        for (final q in bank)
          if (QuestionGovernance.isPublished(q) &&
              ObjectiveQuiz.validate(q) == null)
            q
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
  /// prompts come from the attempt itself so deleted questions still count.
  /// The level is the one recorded with each answer when it was graded, so a
  /// later level change does not move old answers; only attempts saved before
  /// levels were recorded fall back to the current bank ([levelsFromBank]).
  static MistakeReport analyse(
      List<Map<String, dynamic>> attempts, List<Map<String, dynamic>> bank) {
    final byId = {for (final q in bank) q['id'].toString(): q};
    final history = <String, QuestionHistory>{};
    final bySubject = <String, PracticeTally>{};
    final byDifficulty = <int, PracticeTally>{};
    var analysed = 0, legacy = 0, fromBank = 0;
    // Oldest first, so the last write wins for `lastCorrect`.
    for (final attempt in attempts.reversed) {
      if (attempt['grading'] != 'objective_auto') continue;
      analysed++;
      final missed = <String, Map>{
        for (final m in (attempt['missed'] as List? ?? const []))
          if (m is Map) m['questionId'].toString(): m
      };
      final evidence = attempt['questionEvidence'];
      // (question id, correct, recorded level or null when not recorded)
      final rows = <(String, bool, int?)>[];
      if (evidence is List) {
        for (final row in evidence) {
          if (row is Map && row['questionId'] is String) {
            rows.add((
              row['questionId'] as String,
              row['correct'] == true,
              row.containsKey('difficulty')
                  ? (row['difficulty'] as int?) ?? 0
                  : null
            ));
          }
        }
      } else {
        legacy++;
        rows.addAll(missed.keys.map((id) => (id, false, null)));
      }
      for (final (id, correct, recorded) in rows) {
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
        final int level;
        if (recorded != null) {
          level = recorded;
        } else {
          fromBank++;
          level = question == null ? 0 : difficultyOf(question) ?? 0;
        }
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
        byDifficulty: byDifficulty,
        levelsFromBank: fromBank);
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

  // ---------------------------------------------------------------------------
  // Reproducible selection (section_06_item_04 «الأسئلة العشوائية»)

  /// Selection algorithms recorded with each attempt.
  static const shuffleAlgorithm = 'shuffle_v1',
      balancedAlgorithm = 'balanced_v1';

  /// Attempts keep the pool ids up to this size; larger pools keep a hash.
  static const maxStoredPool = 400;

  /// A fresh seed for a new random attempt.
  static int newSeed(Random random) => random.nextInt(1 << 31);

  /// Picks [count] ids from [poolIds] with [seed]. The pool is sorted first,
  /// so the same pool, seed and algorithm always give the same questions in
  /// the same order, whatever order the bank was stored in. The balanced
  /// algorithm takes turns between strata (subject · level) so no single
  /// subject or level fills the attempt while others are available.
  static List<String> seededPick(List<String> poolIds,
      {required int count,
      required int seed,
      String algorithm = shuffleAlgorithm,
      Map<String, String> strata = const {}}) {
    if (count <= 0) throw RangeError.range(count, 1, maxRandomCount, 'count');
    final take = min(count, maxRandomCount);
    final sorted = poolIds.toSet().toList()..sort();
    final random = Random(seed);
    if (algorithm != balancedAlgorithm) {
      sorted.shuffle(random);
      return sorted.take(take).toList();
    }
    final groups = <String, List<String>>{};
    for (final id in sorted) {
      groups.putIfAbsent(strata[id] ?? '', () => <String>[]).add(id);
    }
    final keys = groups.keys.toList()..sort();
    keys.shuffle(random);
    for (final key in keys) {
      groups[key]!.shuffle(random);
    }
    final out = <String>[];
    var round = 0;
    while (out.length < take) {
      var added = false;
      for (final key in keys) {
        final group = groups[key]!;
        if (round < group.length && out.length < take) {
          out.add(group[round]);
          added = true;
        }
      }
      if (!added) break;
      round++;
    }
    return out;
  }

  /// Stratum used by the balanced algorithm.
  static String stratumOf(Map<String, dynamic> q) =>
      '${_subject(q)}·${difficultyOf(q) ?? 0}';

  static String poolHash(List<String> poolIds) {
    final sorted = poolIds.toSet().toList()..sort();
    return sha256.convert(utf8.encode(sorted.join('\n'))).toString();
  }

  /// The record saved with an attempt: why these questions were chosen.
  static Map<String, dynamic> selectionRecord(
      {required String mode,
      required List<Map<String, dynamic>> pool,
      required List<String> pickedIds,
      int? seed,
      String? algorithm,
      int? requested,
      String? subject,
      int? difficulty,
      String scope = ''}) {
    final ids = [for (final q in pool) q['id'].toString()]..sort();
    return {
      'mode': mode,
      if (seed != null) 'seed': seed,
      if (algorithm != null) 'algorithm': algorithm,
      if (requested != null) 'requested': requested,
      if (subject != null) 'subject': subject,
      if (difficulty != null) 'difficulty': difficulty,
      if (scope.isNotEmpty) 'scope': scope,
      'poolSize': ids.length,
      'poolHash': poolHash(ids),
      if (ids.length <= maxStoredPool) 'poolIds': ids,
      if (algorithm == balancedAlgorithm && ids.length <= maxStoredPool)
        'strata': {
          for (final q in pool) q['id'].toString(): stratumOf(q),
        },
      'questionIds': pickedIds,
    };
  }

  /// Explains and re-checks how an attempt's questions were chosen. A random
  /// attempt is reproduced from its recorded pool and seed; [verified] is
  /// true only when the reproduction gives exactly the saved questions.
  static SelectionExplanation explainSelection(Map<String, dynamic> attempt) {
    final raw = attempt['selection'];
    if (raw is! Map) {
      return const SelectionExplanation(
          lines: ['محاولة محفوظة قبل تسجيل طريقة اختيار الأسئلة.'],
          verified: null);
    }
    final selection = Map<String, dynamic>.from(raw);
    final saved = [
      for (final row in (attempt['questionEvidence'] as List? ?? const []))
        if (row is Map) row['questionId'].toString()
    ];
    final lines = <String>[];
    final mode = selection['mode']?.toString() ?? '';
    final poolSize = selection['poolSize'];
    final subject = selection['subject']?.toString();
    final level = selection['difficulty'];
    final filters = [
      if (subject != null) 'المادة: $subject',
      if (level is int) 'المستوى: ${levelLabel(level)}',
    ];
    lines.add(
        'مصدر الأسئلة: الأسئلة المنشورة في البنك وقت البدء ($poolSize سؤالًا مطابقًا)'
        '${filters.isEmpty ? '' : ' — ${filters.join('، ')}'}.');
    final seed = selection['seed'];
    if (seed is! int) {
      lines.add(switch (mode) {
        'retry' || 'retry_last' => 'أسئلة أُخطئ فيها في محاولات سابقة.',
        'difficulty' => 'كل الأسئلة المنشورة في هذا المستوى.',
        _ => 'كل الأسئلة المنشورة المطابقة، دون سحب عشوائي.',
      });
      final listed = (selection['questionIds'] as List?)?.cast<String>();
      return SelectionExplanation(
          lines: lines,
          verified: listed == null ? null : _sameList(listed, saved));
    }
    final algorithm = selection['algorithm']?.toString() ?? shuffleAlgorithm;
    lines.add(algorithm == balancedAlgorithm
        ? 'سحب عشوائي متوازن بين المواد والمستويات بالبذرة $seed.'
        : 'سحب عشوائي بالبذرة $seed.');
    lines.add(
        'المطلوب ${selection['requested'] ?? saved.length} وسُحب ${saved.length}.');
    final pool = (selection['poolIds'] as List?)?.cast<String>();
    if (pool == null) {
      lines.add('المجموعة أكبر من $maxStoredPool سؤال، فحُفظت بصمتها فقط؛ '
          'يتحقق منها ضد البنك عند توفره.');
      return SelectionExplanation(lines: lines, verified: null);
    }
    if (poolHash(pool) != selection['poolHash']) {
      lines.add('بصمة المجموعة المحفوظة لا تطابق قائمتها.');
      return SelectionExplanation(lines: lines, verified: false);
    }
    final strata = (selection['strata'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
        const <String, String>{};
    final again = seededPick(pool,
        count: (selection['requested'] as int?) ?? saved.length,
        seed: seed,
        algorithm: algorithm,
        strata: strata);
    final ok = _sameList(again, saved);
    lines.add(ok
        ? 'أُعيد السحب من المجموعة والبذرة نفسها فأعطى الأسئلة نفسها بالترتيب نفسه.'
        : 'إعادة السحب لم تعطِ الأسئلة المحفوظة؛ راجع المحاولة.');
    return SelectionExplanation(lines: lines, verified: ok);
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Level calibration (section_06_item_05 «مستويات الصعوبة»)

  /// Answers needed before a level suggestion is offered.
  static const calibrationMinimum = 5;

  /// Per-question success rates from saved attempts, with a suggested level.
  /// A suggestion is advice only: changing a level is a person's decision,
  /// and it never changes the level recorded with earlier answers.
  static List<LevelCalibration> calibration(
      List<Map<String, dynamic>> attempts, List<Map<String, dynamic>> bank) {
    final tallies = <String, PracticeTally>{};
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto') continue;
      final evidence = attempt['questionEvidence'];
      if (evidence is! List) continue;
      for (final row in evidence) {
        if (row is! Map || row['questionId'] is! String) continue;
        final t =
            tallies.putIfAbsent(row['questionId'] as String, PracticeTally.new);
        t.answered++;
        if (row['correct'] == true) t.correct++;
      }
    }
    final out = <LevelCalibration>[];
    for (final q in bank) {
      if (q['archived'] == true) continue;
      final t = tallies[q['id'].toString()];
      if (t == null) continue;
      final current = difficultyOf(q);
      int? suggested;
      if (t.answered >= calibrationMinimum) {
        final rate = t.correct / t.answered;
        suggested = rate >= .85 ? easy : (rate <= .40 ? hard : medium);
      }
      out.add(LevelCalibration(
          questionId: q['id'].toString(),
          prompt: q['prompt']?.toString() ?? '',
          current: current,
          suggested: suggested,
          tally: t));
    }
    out.sort((a, b) {
      final byChange = (b.differs ? 1 : 0).compareTo(a.differs ? 1 : 0);
      return byChange != 0
          ? byChange
          : b.tally.answered.compareTo(a.tally.answered);
    });
    return out;
  }
}

/// Why an attempt's questions were chosen, and whether it re-checks.
class SelectionExplanation {
  const SelectionExplanation({required this.lines, required this.verified});
  final List<String> lines;

  /// true: reproduced exactly; false: mismatch; null: cannot be re-checked.
  final bool? verified;
}

/// Success rate of one question and the level its answers suggest.
class LevelCalibration {
  LevelCalibration(
      {required this.questionId,
      required this.prompt,
      required this.current,
      required this.suggested,
      required this.tally});
  final String questionId;
  final String prompt;
  final int? current;

  /// Null until [QuizPractice.calibrationMinimum] answers exist.
  final int? suggested;
  final PracticeTally tally;
  bool get differs => suggested != null && suggested != current;
}
