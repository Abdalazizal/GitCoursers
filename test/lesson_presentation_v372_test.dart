import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_presentation.dart';

void main() {
  List<Map<String, dynamic>> chain() {
    final rows = <Map<String, dynamic>>[];
    String? parent;
    for (final type in AcademyCurriculum.types) {
      final row = AcademyCurriculum.create(
          id: type,
          type: type,
          title: type,
          parentId: parent,
          body: type == 'lesson' ? 'صفحة أولى\n\nصفحة ثانية\n\nصفحة ثالثة' : '',
          outcome: 'هدف',
          now: DateTime.utc(2026, 11, 15));
      row['status'] = 'published';
      rows.add(row);
      parent = type;
    }
    return rows;
  }

  test('الشرائح تعتمد محتوى الدرس المنشور دون نص وهمي', () {
    final nodes = chain();
    expect(LessonPresentation.slides('lesson', nodes),
        ['صفحة أولى', 'صفحة ثانية', 'صفحة ثالثة']);
    expect(LessonPresentation.lessons(nodes).length, 1);
    nodes.first['status'] = 'draft';
    expect(LessonPresentation.lessons(nodes), isEmpty);
    expect(() => LessonPresentation.slides('lesson', nodes), throwsStateError);
  });
  test('الانتقال محصور بين أول وآخر شريحة', () {
    expect(LessonPresentation.move(0, -1, 3), 0);
    expect(LessonPresentation.move(0, 1, 3), 1);
    expect(LessonPresentation.move(2, 1, 3), 2);
    expect(() => LessonPresentation.move(0, 1, 0), throwsRangeError);
  });
}
