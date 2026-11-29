import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';

void main() {
  test('يرفض استيراد بنك أسئلة به خيار ناقص قبل تغيير البيانات', () {
    final payload = WorkspaceBackupCodec.encode({
      ObjectiveQuiz.questionsKey: [
        {
          'id': 'q1',
          'prompt': 'مثال',
          'options': ['أ', 'ب', 'ج', ''],
          'correctIndex': 2
        },
      ],
    });
    expect(
        () =>
            WorkspaceBackupCodec.decode(payload, [ObjectiveQuiz.questionsKey]),
        throwsFormatException);
  });
  test('يحافظ على الأسئلة الصالحة والتخزين القديم', () {
    final records = <Map<String, dynamic>>[
      {
        'id': 'q1',
        'prompt': 'مثال',
        'options': ['أ', 'ب', 'ج', 'د'],
        'correctIndex': 2
      },
    ];
    final payload =
        WorkspaceBackupCodec.encode({ObjectiveQuiz.questionsKey: records});
    expect(
        WorkspaceBackupCodec.decode(
            payload, [ObjectiveQuiz.questionsKey])[ObjectiveQuiz.questionsKey],
        records);
  });
  test('يرفض تقارير نتائج مزيفة غير متطابقة', () {
    final payload = WorkspaceBackupCodec.encode({
      ObjectiveQuiz.attemptsKey: [
        {
          'id': 'a',
          'grading': 'objective_auto',
          'total': 5,
          'correct': 1,
          'percent': 100,
          'completedAt': '2026-11-14T00:00:00Z',
          'missed': [],
          'bySubject': {}
        },
      ]
    });
    expect(
        () => WorkspaceBackupCodec.decode(payload, [ObjectiveQuiz.attemptsKey]),
        throwsFormatException);
  });
}
