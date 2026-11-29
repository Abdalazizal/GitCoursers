import 'academy_curriculum.dart';
import 'lesson_reading.dart';

/// Interactive slide representation of a published text lesson.
/// This does not import PowerPoint or generate multimedia presentations.
class LessonPresentation {
  static List<String> slides(
      String lessonId, List<Map<String, dynamic>> nodes) {
    final lesson = LessonReading.lesson(lessonId, nodes);
    final paragraphs = LessonReading.paragraphs(lesson);
    if (paragraphs.isEmpty) {
      throw const FormatException('لا يوجد محتوى دراسي للعرض');
    }
    return List.unmodifiable(paragraphs);
  }

  static int move(int current, int delta, int length) {
    if (length < 1 || current < 0 || current >= length) {
      throw RangeError('مؤشر الشريحة غير صالح');
    }
    return (current + delta).clamp(0, length - 1).toInt();
  }

  static List<Map<String, dynamic>> lessons(List<Map<String, dynamic>> nodes) =>
      AcademyCurriculum.filter(nodes, type: 'lesson')
          .where((n) => LessonReading.paragraphs(n).isNotEmpty)
          .toList();
}
