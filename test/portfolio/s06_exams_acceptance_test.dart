// Acceptance tests for portfolio systems section_06_item_01, _02, _04, _05.
// Each group names the acceptance line it proves.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/assessments/question_governance.dart';
import 'package:smart_horizons_academy/core/assessments/quiz_practice.dart';
import 'package:smart_horizons_academy/core/assessments/quiz_session.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/assessments/objective_quiz_screen.dart';

import '../support/widget_hive.dart';

final now = DateTime.utc(2026, 12, 8, 9);

Map<String, dynamic> question(String id,
        {String? status = QuestionGovernance.published,
        int? difficulty,
        String subject = 'شبكات',
        String explanation = 'لأن الخيار الأول هو التعريف الصحيح.'}) =>
    {
      'id': id,
      'prompt': 'سؤال $id',
      'subject': subject,
      'skillId': '',
      'options': ['صحيح $id', 'خطأ أ', 'خطأ ب', 'خطأ ج'],
      'correctIndex': 0,
      'explanation': explanation,
      if (difficulty != null) 'difficulty': difficulty,
      if (status != null) 'status': status,
      'archived': false,
      'updatedAt': '2026-11-01T00:00:00.000Z',
    };

void main() {
  group('section_06_item_01 بنك الأسئلة: لا ينشر سؤال بلا إجابة مرجعية وتفسير',
      () {
    test(
        'a question without an explanation can be neither submitted nor published',
        () {
      final draft =
          question('q1', status: QuestionGovernance.draft, explanation: '');
      expect(
          () => QuestionGovernance.transition(
              draft, QuestionGovernance.inReview,
              now: now),
          throwsFormatException);
      final inReview = {...draft, 'status': QuestionGovernance.inReview};
      expect(
          () => QuestionGovernance.transition(
              inReview, QuestionGovernance.published,
              now: now, reviewer: 'المراجع'),
          throwsFormatException);
      expect(QuestionGovernance.publishIssues(draft),
          contains('اكتب تفسيرًا للإجابة المرجعية قبل النشر'));
    });

    test(
        'publishing needs a named reviewer; only published questions reach quizzes',
        () {
      final draft = question('q1', status: QuestionGovernance.draft);
      final review = QuestionGovernance.transition(
          draft, QuestionGovernance.inReview,
          now: now);
      expect(
          () => QuestionGovernance.transition(
              review, QuestionGovernance.published,
              now: now),
          throwsFormatException);
      final published = QuestionGovernance.transition(
          review, QuestionGovernance.published,
          now: now, reviewer: 'أ. سارة');
      expect(published['reviewedBy'], 'أ. سارة');
      expect((published['reviewLog'] as List).length, 2);
      final pool = QuizPractice.active([
        draft,
        {...review, 'id': 'q2'},
        {...published, 'id': 'q3'}
      ]);
      expect(pool.map((q) => q['id']), ['q3']);
      // Skipping review is not allowed.
      expect(
          () => QuestionGovernance.transition(
              draft, QuestionGovernance.published,
              now: now, reviewer: 'x'),
          throwsStateError);
    });

    test(
        'editing the content of a published question returns it to draft; '
        'a level change keeps it published and is logged', () {
      final published = question('q1', difficulty: 1);
      final reworded = QuestionGovernance.applyEdit(
          published, {...published, 'prompt': 'نص جديد'},
          now: now);
      expect(reworded['status'], QuestionGovernance.draft);
      expect(reworded['version'], 2);
      final relevelled = QuestionGovernance.applyEdit(
          published, {...published, 'difficulty': 3},
          now: now);
      expect(relevelled['status'], QuestionGovernance.published);
      expect((relevelled['difficultyHistory'] as List).single,
          {'from': 1, 'to': 3, 'at': now.toIso8601String()});
    });

    test(
        'questions saved before the lifecycle stay usable but are flagged '
        'when they lack an explanation', () {
      final legacy = question('old', status: null, explanation: '');
      expect(QuestionGovernance.isLegacy(legacy), isTrue);
      expect(QuestionGovernance.isPublished(legacy), isTrue);
      expect(QuestionGovernance.qualityIssues(legacy, [legacy]).first,
          contains('منشور سابقًا بلا تفسير'));
    });
  });

  group('section_06_item_02 الاختبارات القصيرة: يُحفظ تقدم محاولة عند الانقطاع',
      () {
    final bank = [question('a'), question('b'), question('c')];

    test(
        'answers are saved and an interrupted attempt resumes within the policy window',
        () {
      const policy = QuizPolicy(resumeHours: 24);
      var s = QuizSession.start(questions: bank, policy: policy, now: now);
      s = QuizSession.answer(s, 0, 0, now: now);
      s = QuizSession.move(s, 1, now: now);
      // Reopened four hours later: the same questions, answers and position.
      final later = now.add(const Duration(hours: 4));
      expect(QuizSession.resumeIssue(s, bank, policy, later), isNull);
      expect(QuizSession.answers(s), [0, null, null]);
      expect(s['position'], 1);
      expect(
          QuizSession.questions(s, bank).map((q) => q['id']), ['a', 'b', 'c']);
    });

    test(
        'resume is refused after the window, when the policy forbids it, '
        'or when a question changed after the start', () {
      const policy = QuizPolicy(resumeHours: 1);
      final s = QuizSession.start(questions: bank, policy: policy, now: now);
      expect(
          QuizSession.resumeIssue(
              s, bank, policy, now.add(const Duration(hours: 2))),
          contains('انتهت مهلة الاستئناف'));
      expect(
          QuizSession.resumeIssue(
              s, bank, const QuizPolicy(resumeHours: 0), now),
          contains('لا تسمح'));
      final edited = [
        {...bank[0], 'updatedAt': '2026-12-01T00:00:00.000Z'},
        bank[1],
        bank[2]
      ];
      expect(QuizSession.resumeIssue(s, edited, policy, now),
          contains('عُدّل أحد أسئلة المحاولة'));
    });

    test(
        'instant feedback locks an answer; the time limit ends the attempt '
        'and unanswered questions count as wrong', () {
      const policy = QuizPolicy(timeLimitMinutes: 10, instantFeedback: true);
      var s = QuizSession.start(questions: bank, policy: policy, now: now);
      s = QuizSession.answer(s, 0, 0, now: now);
      expect(() => QuizSession.answer(s, 0, 1, now: now), throwsStateError);
      final late = now.add(const Duration(minutes: 11));
      expect(QuizSession.timeLeft(s, late), Duration.zero);
      expect(() => QuizSession.answer(s, 1, 0, now: late), throwsStateError);
      expect(
          () => QuizSession.gradingAnswers(s, timeUp: false), throwsStateError);
      final graded = ObjectiveQuiz.grade(
          questions: bank,
          answers: QuizSession.gradingAnswers(s, timeUp: true),
          completedAt: late,
          allowUnanswered: true);
      expect(graded['correct'], 1);
      expect((graded['missed'] as List).length, 2);
      expect((graded['missed'] as List).every((m) => m['unanswered'] == true),
          isTrue);
    });

    test('the daily attempt limit blocks a new graded attempt', () {
      const policy = QuizPolicy(maxAttemptsPerDay: 1);
      expect(policy.retakeBlocked([], now), isNull);
      expect(
          policy.retakeBlocked([
            {'completedAt': now.toIso8601String()}
          ], now),
          contains('حد المحاولات اليومي'));
    });

    testWidgets(
        'closing the quiz mid-attempt and reopening it resumes the saved answers',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dir = WidgetHive.tempDir('s06_resume_');
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        final s = LocalStore.fromBox(await Hive.openBox<String>('s06_resume'));
        await s.writeRecords(ObjectiveQuiz.questionsKey, bank);
        return s;
      }))!;
      await tester
          .pumpWidget(MaterialApp(home: ObjectiveQuizScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('بدء اختبار جديد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('صحيح a'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('التالي'));
      await settleStorage(tester);
      expect(find.text('السؤال 2 من 3'), findsOneWidget);

      // The app is closed: a new screen instance reads only the store.
      await tester.pumpWidget(const SizedBox());
      await tester
          .pumpWidget(MaterialApp(home: ObjectiveQuizScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('محاولة غير مكتملة محفوظة'), findsOneWidget);
      await tester.tap(find.text('استئناف المحاولة'));
      await tester.pumpAndSettle();
      expect(find.text('السؤال 2 من 3'), findsOneWidget);
      await tester.tap(find.text('السابق'));
      await settleStorage(tester);
      expect(
          tester
              .widget<Icon>(find.descendant(
                  of: find.ancestor(
                      of: find.text('صحيح a'), matching: find.byType(ListTile)),
                  matching: find.byType(Icon)))
              .icon,
          Icons.radio_button_checked);
    });
  });

  group(
      'section_06_item_04 الأسئلة العشوائية: يمكن مراجعة سبب اختيار الأسئلة لكل محاولة',
      () {
    final pool = [
      for (var i = 0; i < 12; i++)
        question('q$i',
            subject: i.isEven ? 'شبكات' : 'أمن', difficulty: 1 + i % 3)
    ];
    final ids = [for (final q in pool) q['id'] as String];

    test(
        'the same pool and seed give the same questions in the same order, '
        'whatever order the bank is stored in', () {
      final a = QuizPractice.seededPick(ids, count: 5, seed: 42);
      final b =
          QuizPractice.seededPick(ids.reversed.toList(), count: 5, seed: 42);
      expect(a, b);
      expect(a.toSet().length, 5);
      expect(QuizPractice.seededPick(ids, count: 5, seed: 43), isNot(a));
    });

    test('each attempt records why its questions were chosen and re-checks it',
        () {
      final picked = QuizPractice.seededPick(ids, count: 4, seed: 7);
      final selection = QuizPractice.selectionRecord(
          mode: 'random',
          pool: pool,
          pickedIds: picked,
          seed: 7,
          algorithm: QuizPractice.shuffleAlgorithm,
          requested: 4);
      final byId = {for (final q in pool) q['id']: q};
      final attempt = ObjectiveQuiz.grade(
          questions: [for (final id in picked) byId[id]!],
          answers: [0, 0, 1, 0],
          completedAt: now)
        ..['selection'] = selection;
      final why = QuizPractice.explainSelection(attempt);
      expect(why.verified, isTrue);
      expect(why.lines.join(' '), contains('بالبذرة 7'));
      expect(why.lines.join(' '), contains('12 سؤالًا'));
      // A tampered attempt is detected, not silently accepted.
      final tampered = {
        ...attempt,
        'selection': {...selection, 'seed': 8}
      };
      expect(QuizPractice.explainSelection(tampered).verified, isFalse);
      expect(QuizPractice.explainSelection({'questionEvidence': []}).verified,
          isNull);
    });

    test('balanced selection takes turns between subjects and levels', () {
      final strata = {
        for (final q in pool) q['id'] as String: QuizPractice.stratumOf(q)
      };
      final picked = QuizPractice.seededPick(ids,
          count: 6,
          seed: 3,
          algorithm: QuizPractice.balancedAlgorithm,
          strata: strata);
      // Six strata (2 subjects x 3 levels): one question from each.
      expect(picked.map((id) => strata[id]).toSet().length, 6);
    });

    testWidgets(
        'a random attempt saved from the screen explains and re-checks its selection',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dir = WidgetHive.tempDir('s06_random_');
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        final s = LocalStore.fromBox(await Hive.openBox<String>('s06_random'));
        await s.writeRecords(ObjectiveQuiz.questionsKey, pool);
        return s;
      }))!;
      await tester.pumpWidget(MaterialApp(
          home: ObjectiveQuizScreen(
              store: store,
              practice: QuizPracticeMode.random,
              random: Random(5))));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ابدأ اختبارًا عشوائيًا'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 10; i++) {
        final option = find.byWidgetPredicate(
            (w) => w is Text && RegExp(r'^صحيح q\d+$').hasMatch(w.data ?? ''));
        await tester.tap(option.first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(i == 9 ? 'تصحيح وحفظ النتيجة' : 'التالي'));
        await settleStorage(tester);
      }
      expect(find.text('سبب اختيار الأسئلة'), findsOneWidget);
      expect(find.textContaining('أُعيد السحب من المجموعة والبذرة نفسها'),
          findsOneWidget);
      final saved = store.readRecords(ObjectiveQuiz.attemptsKey).single;
      expect(QuizPractice.explainSelection(saved).verified, isTrue);
      expect(store.readRecords(QuizSession.key), isEmpty);
    });
  });

  group(
      'section_06_item_05 مستويات الصعوبة: تغيير مستوى سؤال لا يمس محاولات قديمة',
      () {
    test(
        'an answer keeps the level recorded at grading after the level changes',
        () {
      final easy = question('q1', difficulty: 1);
      final attempt = ObjectiveQuiz.grade(
          questions: [easy], answers: [1], completedAt: now);
      expect((attempt['questionEvidence'] as List).single['difficulty'], 1);
      final hardNow = {...easy, 'difficulty': 3};
      final report = QuizPractice.analyse([attempt], [hardNow]);
      expect(report.byDifficulty.keys, [1]);
      expect(report.levelsFromBank, 0);
    });

    test(
        'attempts saved before levels were recorded fall back to the bank, and say so',
        () {
      final legacy = {
        'grading': 'objective_auto',
        'missed': [],
        'questionEvidence': [
          {'questionId': 'q1', 'correct': true}
        ],
      };
      final report =
          QuizPractice.analyse([legacy], [question('q1', difficulty: 2)]);
      expect(report.byDifficulty.keys, [2]);
      expect(report.levelsFromBank, 1);
    });

    test(
        'a level is suggested only after five answers and never applied by itself',
        () {
      final q = question('q1', difficulty: 3);
      List<Map<String, dynamic>> attempts(int n) => [
            for (var i = 0; i < n; i++)
              ObjectiveQuiz.grade(
                  questions: [q], answers: [0], completedAt: now)
          ];
      expect(
          QuizPractice.calibration(attempts(4), [q]).single.suggested, isNull);
      final c = QuizPractice.calibration(attempts(5), [q]).single;
      expect(c.suggested, QuizPractice.easy);
      expect(c.differs, isTrue);
      expect(q['difficulty'], 3);
    });
  });
}
