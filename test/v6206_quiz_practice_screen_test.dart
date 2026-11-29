import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/assessments/quiz_practice.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/assessments/objective_quiz_screen.dart';

import 'support/widget_hive.dart';

Map<String, dynamic> q(String id, {int? difficulty}) => {
      'id': id,
      'prompt': 'سؤال $id',
      'subject': 'رياضيات',
      'skillId': '',
      'options': ['صحيح $id', 'خطأ أ', 'خطأ ب', 'خطأ ج'],
      'correctIndex': 0,
      if (difficulty != null) 'difficulty': difficulty,
      'archived': false,
      'updatedAt': '2026-11-01T00:00:00.000',
    };

void main() {
  WidgetHive.register();
  final bank = [for (var i = 1; i <= 8; i++) q('$i', difficulty: 1 + i % 3)];

  Future<LocalStore> open(WidgetTester tester, String box,
      QuizPracticeMode mode, List<Map<String, dynamic>> attempts) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('quiz_practice_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final s = LocalStore.fromBox(await Hive.openBox<String>(box));
      await s.writeRecords(ObjectiveQuiz.questionsKey, bank);
      if (attempts.isNotEmpty) {
        await s.writeRecords(ObjectiveQuiz.attemptsKey, attempts);
      }
      return s;
    }))!;
    await tester.pumpWidget(MaterialApp(
        home: ObjectiveQuizScreen(
            store: store, practice: mode, random: Random(7))));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> answerAllCorrectly(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      final option = find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^صحيح \d+$').hasMatch(w.data ?? ''));
      await tester.ensureVisible(option.first);
      await tester.tap(option.first);
      await tester.pumpAndSettle();
      final next = find.text(i == count - 1 ? 'تصحيح وحفظ النتيجة' : 'التالي');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await settleStorage(tester);
    }
  }

  testWidgets('random practice draws the chosen count and saves the attempt',
      (tester) async {
    final store = await open(tester, 'qp_random', QuizPracticeMode.random, []);
    expect(find.text('الأسئلة العشوائية'), findsWidgets);
    await tester.tap(find.textContaining('ابدأ اختبارًا عشوائيًا (8 من 8)'));
    await tester.pumpAndSettle();
    expect(find.text('السؤال 1 من 8'), findsOneWidget);
    await answerAllCorrectly(tester, 8);
    final saved = store.readRecords(ObjectiveQuiz.attemptsKey).single;
    expect(saved['practice'], 'random');
    expect(saved['percent'], 100);
  });

  testWidgets('retry runs only the questions missed in the last attempt',
      (tester) async {
    final last = ObjectiveQuiz.grade(
        questions: bank.take(4).toList(),
        answers: [0, 1, 0, 2],
        completedAt: DateTime(2026, 11, 2));
    final store =
        await open(tester, 'qp_retry', QuizPracticeMode.retry, [last]);
    expect(find.text('أخطاء آخر محاولة (2)'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'ابدأ').first);
    await tester.pumpAndSettle();
    expect(find.text('السؤال 1 من 2'), findsOneWidget);
    expect(find.text('سؤال 2'), findsOneWidget);
    await answerAllCorrectly(tester, 2);
    final attempts = store.readRecords(ObjectiveQuiz.attemptsKey);
    expect(attempts.length, 2, reason: 'earlier attempt is kept unchanged');
    expect(attempts.first['practice'], 'retry_last');
    expect(attempts.first['total'], 2);
    expect(attempts.last['correct'], 2);
  });

  testWidgets('mistake analysis lists the most missed questions',
      (tester) async {
    final a1 = ObjectiveQuiz.grade(
        questions: bank.take(3).toList(),
        answers: [1, 1, 0],
        completedAt: DateTime(2026, 11, 1));
    final a2 = ObjectiveQuiz.grade(
        questions: bank.take(2).toList(),
        answers: [1, 0],
        completedAt: DateTime(2026, 11, 2));
    await open(tester, 'qp_mistakes', QuizPracticeMode.mistakes, [a2, a1]);
    expect(find.text('محاولات محللة: 2'), findsOneWidget);
    expect(find.text('ما زالت خاطئة: 1'), findsOneWidget);
    expect(find.text('الأسئلة الأكثر خطأ'), findsOneWidget);
    expect(find.textContaining('أخطأت 2 من 2'), findsOneWidget);
    expect(find.textContaining('صُحّحت لاحقًا'), findsOneWidget);
  });

  testWidgets('difficulty view counts levels and starts one level',
      (tester) async {
    await open(tester, 'qp_level', QuizPracticeMode.difficulty, []);
    // Ids 1..8 with difficulty 1 + i % 3: easy {3,6}, medium {1,4,7},
    // hard {2,5,8}.
    expect(find.text('سهل — 2 سؤال نشط'), findsOneWidget);
    expect(find.text('صعب — 3 سؤال نشط'), findsOneWidget);
    expect(find.text('غير محدد — 0 سؤال نشط'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'ابدأ').first);
    await tester.pumpAndSettle();
    expect(find.text('السؤال 1 من 2'), findsOneWidget);
  });
}
