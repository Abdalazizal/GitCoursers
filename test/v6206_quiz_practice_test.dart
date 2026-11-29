import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/assessments/quiz_practice.dart';

Map<String, dynamic> q(String id,
        {String subject = 'رياضيات', int? difficulty, bool archived = false}) =>
    {
      'id': id,
      'prompt': 'سؤال $id',
      'subject': subject,
      'options': ['أ', 'ب', 'ج', 'د'],
      'correctIndex': 0,
      if (difficulty != null) 'difficulty': difficulty,
      'archived': archived,
      'updatedAt': '2026-11-01T00:00:00.000',
    };

Map<String, dynamic> attempt(
        List<Map<String, dynamic>> questions, List<int> answers, int day) =>
    ObjectiveQuiz.grade(
        questions: questions,
        answers: answers,
        completedAt: DateTime(2026, 11, day));

void main() {
  test('difficulty is optional and validated', () {
    expect(ObjectiveQuiz.validate(q('1')), isNull);
    expect(ObjectiveQuiz.validate(q('1', difficulty: 3)), isNull);
    expect(ObjectiveQuiz.validate({...q('1'), 'difficulty': 4}),
        'مستوى الصعوبة غير صالح');
    expect(ObjectiveQuiz.validate({...q('1'), 'difficulty': '2'}),
        'مستوى الصعوبة غير صالح');
    expect(QuizPractice.difficultyOf(q('1', difficulty: 2)), 2);
    expect(QuizPractice.difficultyOf(q('1')), isNull);
  });

  test('pool excludes archived and invalid questions', () {
    final bank = [
      q('1'),
      q('2', archived: true),
      {
        ...q('3'),
        'options': ['أ']
      },
    ];
    expect(QuizPractice.active(bank).map((e) => e['id']), ['1']);
  });

  test('level counts and filters by subject and difficulty', () {
    final bank = [
      q('1', difficulty: 1),
      q('2', difficulty: 3, subject: 'علوم'),
      q('3'),
      q('4', difficulty: 3),
    ];
    expect(QuizPractice.levelCounts(bank), {0: 1, 1: 1, 2: 0, 3: 2});
    expect(QuizPractice.subjects(bank), ['رياضيات', 'علوم']);
    expect(
        QuizPractice.filter(bank, subject: 'رياضيات', difficulty: 3)
            .map((e) => e['id']),
        ['4']);
    expect(QuizPractice.filter(bank, difficulty: 0).map((e) => e['id']), ['3']);
  });

  test('random pick is a bounded subset without repeats', () {
    final pool = [for (var i = 0; i < 30; i++) q('$i')];
    final a = QuizPractice.pickRandom(pool, count: 10, random: Random(1));
    final b = QuizPractice.pickRandom(pool, count: 10, random: Random(1));
    expect(a.length, 10);
    expect(a.map((e) => e['id']).toSet().length, 10);
    expect(a.map((e) => e['id']), b.map((e) => e['id']),
        reason: 'same seed, same draw');
    expect(
        QuizPractice.pickRandom(pool.take(3).toList(),
                count: 10, random: Random(2))
            .length,
        3);
    expect(() => QuizPractice.pickRandom(pool, count: 0, random: Random()),
        throwsRangeError);
  });

  test('mistake analysis aggregates evidence across attempts', () {
    final bank = [
      q('1', difficulty: 1),
      q('2', difficulty: 3, subject: 'علوم'),
      q('3'),
    ];
    // Stored newest first. Day 1: 1 wrong, 2 wrong, 3 right.
    // Day 2: 1 right, 2 wrong.
    final attempts = [
      attempt([bank[0], bank[1]], [0, 2], 2),
      attempt(bank, [1, 1, 0], 1),
    ];
    final r = QuizPractice.analyse(attempts, bank);
    expect(r.attemptsAnalysed, 2);
    expect(r.legacyAttempts, 0);
    expect(r.questions.map((h) => h.questionId), ['2', '1'],
        reason: 'most missed first');
    final two = r.questions.first;
    expect(two.tally.wrong, 2);
    expect(two.lastCorrect, isFalse);
    expect(two.correctAnswer, 'أ');
    expect(r.questions[1].lastCorrect, isTrue, reason: 'corrected later');
    expect(r.bySubject['علوم']!.percent, 0);
    expect(r.bySubject['رياضيات']!.answered, 3);
    expect(r.byDifficulty[3]!.wrong, 2);
    expect(r.byDifficulty[1]!.percent, 50);
  });

  test('legacy attempts without evidence count their misses only', () {
    final bank = [q('1'), q('2')];
    final legacy = attempt(bank, [1, 0], 1)..remove('questionEvidence');
    final r = QuizPractice.analyse([legacy], bank);
    expect(r.legacyAttempts, 1);
    expect(r.questions.single.questionId, '1');
    expect(r.questions.single.tally.answered, 1);
  });

  test('retry sets: last attempt vs still wrong, active questions only', () {
    final bank = [q('1'), q('2'), q('3')];
    final attempts = [
      attempt([bank[0]], [1], 3), // newest: 1 wrong
      attempt(bank, [0, 1, 1], 2), // 2 and 3 wrong
    ];
    expect(
        QuizPractice.retrySet(attempts, bank, RetryScope.lastAttempt), {'1'});
    expect(QuizPractice.retrySet(attempts, bank, RetryScope.stillWrong),
        {'1', '2', '3'});
    final archivedBank = [
      bank[0],
      {...bank[1], 'archived': true},
      bank[2]
    ];
    expect(QuizPractice.retrySet(attempts, archivedBank, RetryScope.stillWrong),
        {'1', '3'});
    expect(
        QuizPractice.retrySet(const [], bank, RetryScope.lastAttempt), isEmpty);
  });
}
