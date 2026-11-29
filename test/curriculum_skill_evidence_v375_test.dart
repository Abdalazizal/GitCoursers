import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_skill_evidence.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_learning_path.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/storage/extended_backup_validation.dart';

void main() {
  final date = DateTime.utc(2026, 11, 15, 10);
  Map<String, dynamic> node(String id, String type, String? parent) => {
        ...AcademyCurriculum.create(
            id: id,
            type: type,
            title: id,
            parentId: parent,
            body: type == 'lesson' ? 'نص الدرس' : '',
            outcome: type == 'skill' || type == 'lesson' ? 'مخرج' : '',
            now: date),
        'status': 'published',
      };
  List<Map<String, dynamic>> nodes() => [
        node('field', 'field', null),
        node('discipline', 'discipline', 'field'),
        node('track', 'track', 'discipline'),
        node('program', 'program', 'track'),
        node('course', 'course', 'program'),
        node('unit', 'unit', 'course'),
        node('first', 'lesson', 'unit'),
        node('skill', 'skill', 'first'),
        node('second', 'lesson', 'unit'),
      ];
  List<Map<String, dynamic>> links() => [
        {'id': 'skill_to_second', 'beforeId': 'skill', 'afterId': 'second'},
      ];
  List<Map<String, dynamic>> questions({int count = 5}) => [
        for (var i = 0; i < count; i++)
          <String, dynamic>{
            'id': 'q$i',
            'prompt': 'السؤال $i',
            'options': ['أ', 'ب', 'ج', 'د'],
            'correctIndex': 0,
            'skillId': 'skill',
            'subject': 'مهارة',
            'updatedAt': date.toIso8601String(),
            'archived': false,
          },
      ];
  Map<String, dynamic> take(
      List<Map<String, dynamic>> bank, List<int> responses) {
    return ObjectiveQuiz.grade(questions: [
      for (final q in bank) {...q, 'skillVersion': date.toIso8601String()}
    ], answers: responses, completedAt: date.add(const Duration(hours: 1)));
  }

  Set<String> passed(List<Map<String, dynamic>> questions,
          List<Map<String, dynamic>> attempts,
          {List<Map<String, dynamic>>? catalog}) =>
      CurriculumSkillEvidence.passedSkillIds(
          nodes: catalog ?? nodes(), questions: questions, attempts: attempts);

  test('three correct, version-matching questions unblock dependent lesson',
      () {
    final bank = questions(count: 3);
    final saved = take(bank, [0, 0, 0]);
    expect(saved['correct'], 3);
    expect((saved['questionEvidence'] as List).length, 3);
    expect(passed(bank, [saved]), contains('skill'));
    final path = CurriculumLearningPath.build(
        nodes: nodes(),
        links: links(),
        progress: [],
        questions: bank,
        attempts: [saved]);
    expect(path.singleWhere((lesson) => lesson.id == 'second').status,
        CurriculumLearningPath.ready);
    expect(
        LessonReading.incompletePrerequisites('second', nodes(), links(), [],
            locallyAssessedSkillIds: passed(bank, [saved])),
        isEmpty);
    ExtendedBackupValidation.validate(ObjectiveQuiz.attemptsKey, [saved]);
  });

  test('two questions cannot pass; three of four is below 80 percent', () {
    final tiny = questions(count: 2);
    expect(
        passed(tiny, [
          take(tiny, [0, 0])
        ]),
        isEmpty);
    final bank = questions(count: 4);
    expect(
        passed(bank, [
          take(bank, [0, 0, 0, 1])
        ]),
        isEmpty);
    final good = questions(count: 5);
    expect(
        passed(good, [
          take(good, [0, 0, 0, 0, 1])
        ]),
        contains('skill'));
  });

  test(
      'revising a skill or question invalidates old evidence, without deletion',
      () {
    final bank = questions(count: 3);
    final attempt = take(bank, [0, 0, 0]);
    expect(
        passed(bank, [
          attempt
        ], catalog: [
          for (final n in nodes())
            if (n['id'] == 'skill')
              {
                ...n,
                'updatedAt':
                    date.add(const Duration(minutes: 5)).toIso8601String()
              }
            else
              n
        ]),
        isEmpty);
    expect(
        passed([
          for (final q in bank)
            if (q['id'] == 'q1')
              {
                ...q,
                'updatedAt':
                    date.add(const Duration(minutes: 5)).toIso8601String()
              }
            else
              q
        ], [
          attempt
        ]),
        isEmpty);
    expect(
        passed([
          for (final q in bank)
            if (q['id'] == 'q1') {...q, 'archived': true} else q
        ], [
          attempt
        ]),
        isEmpty);
    expect(passed(bank, [attempt]), contains('skill'));
    // A historical completion flag is preserved, but the route becomes blocked
    // if a newer skill version makes its prerequisite evidence obsolete.
    final lessonPreviouslyDone = [
      {'id': 'second', 'status': 2},
    ];
    final newerCatalog = [
      for (final n in nodes())
        if (n['id'] == 'skill')
          {
            ...n,
            'updatedAt': date.add(const Duration(minutes: 15)).toIso8601String()
          }
        else
          n
    ];
    final recomputed = CurriculumLearningPath.build(
        nodes: newerCatalog,
        links: links(),
        progress: lessonPreviouslyDone,
        questions: bank,
        attempts: [attempt]);
    expect(recomputed.singleWhere((x) => x.id == 'second').status,
        CurriculumLearningPath.blocked);
  });

  test('legacy and inconsistent attempts cannot assert skill completion', () {
    final bank = questions(count: 3);
    final attempt = take(bank, [0, 0, 0]);
    final legacy = {...attempt}..remove('questionEvidence');
    expect(passed(bank, [legacy]), isEmpty);
    final changed = {...attempt, 'correct': 2};
    expect(passed(bank, [changed]), isEmpty);
    expect(
        () => ExtendedBackupValidation.validate(
            ObjectiveQuiz.attemptsKey, [changed]),
        throwsFormatException);
    final duplicate = {
      ...attempt,
      'questionEvidence': [
        for (final row in (attempt['questionEvidence'] as List))
          <String, dynamic>{...row as Map<String, dynamic>},
      ]
    };
    (duplicate['questionEvidence'] as List)[1]['questionId'] = 'q0';
    expect(passed(bank, [duplicate]), isEmpty);
    expect(
        () => ExtendedBackupValidation.validate(
            ObjectiveQuiz.attemptsKey, [duplicate]),
        throwsFormatException);
  });

  test('unpublished skill cannot be unblocked by a locally graded attempt', () {
    final bank = questions(count: 3);
    final attempt = take(bank, [0, 0, 0]);
    final unpublished = [
      for (final n in nodes())
        if (n['id'] == 'skill') {...n, 'status': 'approved'} else n
    ];
    expect(passed(bank, [attempt], catalog: unpublished), isEmpty);
  });
}
