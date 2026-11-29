import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_directory.dart';

void main() {
  Map<String, dynamic> page() => {
        'scope': 'own_verified_learning_directory',
        'institutionId': 'instA',
        'action': 'courses',
        'scanned': 10,
        'items': [],
        'nextCursor': 'course_10'
      };
  test('sparse page retains next cursor', () {
    expect(
        AcademyLearningDirectoryPage.parse(page(), 'instA', 'courses', null)
            .nextCursor,
        'course_10');
  });
  test('wrong scope and nonadvancing cursor rejected', () {
    expect(
        () => AcademyLearningDirectoryPage.parse(
            page(), 'instB', 'courses', null),
        throwsFormatException);
    expect(
        () => AcademyLearningDirectoryPage.parse(
            page(), 'instA', 'courses', 'course_10'),
        throwsFormatException);
  });
}
