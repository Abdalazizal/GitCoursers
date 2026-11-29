import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';

void main() {
  test('معرّف درس المنهج الجديد يستخدم تقدم الدروس دون تغيير هوية المحتوى', () {
    final course = AcademyCurriculum.create(
        id: 'academy_lesson_1',
        type: 'lesson',
        title: 'قوانين الحركة',
        parentId: 'academy_week_1');
    var progress = <Map<String, dynamic>>[];
    progress = LessonProgress.update(progress, course['id'].toString(), 1,
        now: DateTime.utc(2026, 1, 1));
    expect(progress.single['status'], 1);
    progress = LessonProgress.update(progress, course['id'].toString(), 2,
        now: DateTime.utc(2026, 1, 2));
    final initialCompletedAt = progress.single['completedAt'];
    progress = LessonProgress.update(progress, course['id'].toString(), 2,
        now: DateTime.utc(2026, 1, 3));
    expect(progress.single['completedAt'], initialCompletedAt);
    expect(progress.single['id'], 'academy_lesson_1');
    expect(LessonProgress.validate(progress), isEmpty);
  });
}
