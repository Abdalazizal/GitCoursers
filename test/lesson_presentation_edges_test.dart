import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_presentation.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';

void main() {
  test(
      'paragraphs are split by blank lines, including CRLF and lines with spaces',
      () {
    expect(LessonReading.paragraphs({'body': 'أ\r\n\r\nب\n   \nج'}),
        ['أ', 'ب', 'ج']);
  });

  test('a body with no text, or only spaces, has no slides', () {
    expect(LessonReading.paragraphs({'body': ''}), isEmpty);
    expect(LessonReading.paragraphs({'body': '   \n  '}), isEmpty);
    expect(LessonReading.paragraphs({}), isEmpty);
  });

  test('a single paragraph is one slide', () {
    expect(LessonReading.paragraphs({'body': 'فقرة واحدة'}), ['فقرة واحدة']);
  });

  test('a lesson id that does not exist is refused, not shown empty', () {
    expect(() => LessonPresentation.slides('ghost', []), throwsStateError);
  });

  test('moving between slides stops at the first and last slide', () {
    expect(LessonPresentation.move(0, -1, 3), 0);
    expect(LessonPresentation.move(1, 1, 3), 2);
    expect(LessonPresentation.move(1, 5, 3), 2);
    expect(LessonPresentation.move(0, 1, 1), 0);
  });

  test('an empty deck or a position outside it is refused', () {
    expect(() => LessonPresentation.move(0, 0, 0), throwsRangeError);
    expect(() => LessonPresentation.move(3, 0, 3), throwsRangeError);
    expect(() => LessonPresentation.move(-1, 1, 3), throwsRangeError);
  });
}
