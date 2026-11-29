import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/lesson_builder.dart';

void main() {
  test('preserves source paragraphs and adds learning scaffolding', () {
    final result = LessonBuilder.build(
        'الطاقة', 'الفصل الأول:\n\nالطاقة تتحول من شكل إلى آخر.');
    expect(result, contains('# الطاقة'));
    expect(result, contains('### الفصل الأول:'));
    expect(result, contains('الطاقة تتحول من شكل إلى آخر.'));
    expect(result, contains('تطبيق عملي'));
  });
  test('rejects empty source', () {
    expect(() => LessonBuilder.build('عنوان', '  '), throwsFormatException);
  });
}
