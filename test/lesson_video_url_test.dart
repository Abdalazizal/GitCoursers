import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';

void main() {
  test('an https link is accepted and trimmed', () {
    expect(AcademyLessons.cleanVideoUrl('https://a.com/v.mp4'),
        'https://a.com/v.mp4');
    expect(AcademyLessons.cleanVideoUrl('  https://a.com/v.mp4  '),
        'https://a.com/v.mp4');
  });

  test(
      'other schemes, a missing host, spaces, blanks and non-text are rejected',
      () {
    expect(AcademyLessons.cleanVideoUrl('http://a.com/v.mp4'), isNull);
    expect(AcademyLessons.cleanVideoUrl('ftp://a.com/x'), isNull);
    expect(AcademyLessons.cleanVideoUrl('https://'), isNull);
    expect(AcademyLessons.cleanVideoUrl('https://a.com/a b.mp4'), isNull);
    expect(AcademyLessons.cleanVideoUrl(''), isNull);
    expect(AcademyLessons.cleanVideoUrl('   '), isNull);
    expect(AcademyLessons.cleanVideoUrl(5), isNull);
    expect(AcademyLessons.cleanVideoUrl(null), isNull);
  });

  test('the length limit is 500 characters', () {
    // 'https://a.com/' is 14 characters, so 486 more characters make exactly 500.
    final at = 'https://a.com/${'a' * 486}';
    final over = 'https://a.com/${'a' * 487}';
    expect(at.length, 500);
    expect(AcademyLessons.cleanVideoUrl(at), at);
    expect(AcademyLessons.cleanVideoUrl(over), isNull);
  });

  test('absent and blank values are valid; invalid text is not', () {
    expect(AcademyLessons.validVideoUrl(null), isTrue);
    expect(AcademyLessons.validVideoUrl(''), isTrue);
    expect(AcademyLessons.validVideoUrl('https://a.com/v.mp4'), isTrue);
    expect(AcademyLessons.validVideoUrl('http://a.com/v.mp4'), isFalse);
    expect(AcademyLessons.validVideoUrl(5), isFalse);
  });

  test(
      'field issues report one invalid link and nothing else for a clean lesson',
      () {
    expect(
        AcademyLessons.fieldIssues(
            {'type': 'lesson', 'id': 'L1', 'videoUrl': 'http://x'}).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            {'type': 'lesson', 'id': 'L1', 'videoUrl': 'https://a.com/v.mp4'}),
        isEmpty);
  });

  test('the learner view carries only a valid link', () {
    expect(
        AcademyLessons.learnerView(
            {'videoUrl': ' https://a.com/v.mp4 '})['videoUrl'],
        'https://a.com/v.mp4');
    expect(AcademyLessons.learnerView({'videoUrl': 'http://x'})['videoUrl'],
        isNull);
    expect(AcademyLessons.learnerView({})['videoUrl'], isNull);
  });

  test('changing the video link bumps the content version; keeping it does not',
      () {
    final old = {'type': 'lesson', 'contentVersion': 2, 'videoUrl': null};
    final changed = AcademyLessons.stampVersion(
        old, {'type': 'lesson', 'videoUrl': 'https://a.com/v.mp4'});
    final same =
        AcademyLessons.stampVersion(old, {'type': 'lesson', 'videoUrl': null});
    expect(changed['contentVersion'], 3);
    expect(same['contentVersion'], 2);
  });
}
