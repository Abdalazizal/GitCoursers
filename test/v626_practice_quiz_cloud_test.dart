import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_practice_quiz_cloud.dart';

void main() {
  test('question editor validation and server-only answer policy', () {
    final questions = [
      {
        'prompt': 'ما عدد الكواكب؟',
        'options': ['سبعة', 'ثمانية', 'تسعة'],
        'correctIndex': 1
      },
      {
        'prompt': 'ما عاصمة اليمن؟',
        'options': ['صنعاء', 'عدن', 'تعز'],
        'correctIndex': 0
      },
    ];
    expect(AcademyPracticeQuizCloud.validQuestions(questions), isTrue);
    expect(AcademyPracticeQuizCloud.validQuestions([questions[0]]), isFalse);
    final repeated = [...questions];
    repeated[0] = {
      'prompt': 'ما عدد الكواكب؟',
      'options': ['مكرر', 'مكرر'],
      'correctIndex': 1
    };
    expect(AcademyPracticeQuizCloud.validQuestions(repeated), isFalse);
    expect(AcademyPracticeQuizCloud.validDate('2026-02-29'), isFalse);
    expect(AcademyPracticeQuizCloud.validDate('2028-02-29'), isTrue);
    expect(AcademyPracticeQuizCloud.validDate(''), isTrue);
  });
  test('practice directory rejects accidental leaked correct keys', () {
    final quizId = AcademyPracticeQuizCloud.newId();
    expect(
        AcademyPracticeQuizCloud.parse([
          {
            'quizId': quizId,
            'lessonId': 'lesson_a',
            'revision': 1,
            'title': 'اختبار',
            'status': 'published',
            'questions': [
              {
                'prompt': 'سؤال أول مناسب',
                'options': ['أ', 'ب'],
                'correctIndex': 1
              },
              {
                'prompt': 'سؤال ثاني مناسب',
                'options': ['ج', 'د']
              },
            ],
          }
        ], lessonId: 'lesson_a', staff: false),
        isEmpty);
    expect(
        AcademyPracticeQuizCloud.parse([
          {
            'quizId': quizId,
            'lessonId': 'lesson_a',
            'revision': 1,
            'title': 'اختبار',
            'status': 'published',
            'questions': [
              {
                'prompt': 'سؤال أول مناسب',
                'options': ['أ', 'ب']
              },
              {
                'prompt': 'سؤال ثاني مناسب',
                'options': ['ج', 'د']
              },
            ],
          }
        ], lessonId: 'lesson_a', staff: false),
        hasLength(1));
  });
}
