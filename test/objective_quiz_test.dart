import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';

void main() {
  final questions = <Map<String, dynamic>>[
    {
      'id': 'q1',
      'prompt': 'ما الناتج؟',
      'options': ['1', '2', '3', '4'],
      'correctIndex': 1,
      'subject': 'الرياضيات'
    },
    {
      'id': 'q2',
      'prompt': 'أي حرف؟',
      'options': ['أ', 'ب', 'ج', 'د'],
      'correctIndex': 2,
      'subject': 'اللغة العربية'
    },
  ];
  test('تصحيح موضوعي مستقل عن التقييم الذاتي', () {
    final result = ObjectiveQuiz.grade(
        questions: questions,
        answers: [1, 0],
        completedAt: DateTime.utc(2026, 11, 14));
    expect(result['grading'], 'objective_auto');
    expect(result['total'], 2);
    expect(result['correct'], 1);
    expect(result['percent'], 50);
    expect((result['missed'] as List).single['correctAnswer'], 'ج');
    expect((result['bySubject'] as Map)['الرياضيات']['correct'], 1);
  });
  test('يرفض الأسئلة الفارغة والخيارات المكررة', () {
    expect(ObjectiveQuiz.validate({...questions.first, 'prompt': '   '}),
        isNotNull);
    expect(
        ObjectiveQuiz.validate({
          ...questions.first,
          'options': ['1', '1', '3', '4']
        }),
        isNotNull);
    expect(ObjectiveQuiz.validate({...questions.first, 'correctIndex': 4}),
        isNotNull);
  });
  test('يرفض محاولة ناقصة وإجابة خارج المدى', () {
    expect(
        () => ObjectiveQuiz.grade(
            questions: questions,
            answers: [1],
            completedAt: DateTime.utc(2026)),
        throwsArgumentError);
    expect(
        () => ObjectiveQuiz.grade(
            questions: questions,
            answers: [1, 4],
            completedAt: DateTime.utc(2026)),
        throwsRangeError);
  });
}
