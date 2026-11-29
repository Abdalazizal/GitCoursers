import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';

Map<String, dynamic> mk(String id, String type, String title,
    {String? parentId,
    int minutes = 30,
    String status = 'draft',
    String body = '',
    String outcome = '',
    Map<String, dynamic> extra = const {}}) {
  final base = AcademyCurriculum.create(
      id: id,
      type: type,
      title: title,
      parentId: parentId,
      body: body,
      outcome: outcome,
      durationMinutes: minutes,
      now: DateTime.utc(2026, 11, 1));
  return {...base, 'status': status, ...extra};
}

void main() {
  test(
      'activities keep trimmed non-empty lines, drop long ones, and stop at ten',
      () {
    expect(
        AcademyLessons.cleanActivities(['  شرح  ', '', 'x' * 121, 5, 'تمرين']),
        ['شرح', 'تمرين']);
    final many = [for (var i = 0; i < 12; i++) 'نشاط $i'];
    expect(AcademyLessons.cleanActivities(many).length, 10);
    expect(AcademyLessons.cleanActivities('not a list'), isEmpty);
  });

  test(
      'each invalid lesson field is reported once, and other types are ignored',
      () {
    expect(
        AcademyLessons.fieldIssues(mk('L', 'lesson', 'درس',
            extra: {'activities': List.filled(11, 'ن')})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(mk('L', 'lesson', 'درس',
            extra: {'teacherInstructions': 'x' * 2001})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            mk('L', 'lesson', 'درس', extra: {'masteryPercent': 0})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            mk('L', 'lesson', 'درس', extra: {'masteryPercent': 101})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            mk('L', 'lesson', 'درس', extra: {'masteryPercent': '50'})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            mk('L', 'lesson', 'درس', extra: {'contentVersion': 0})).length,
        1);
    expect(
        AcademyLessons.fieldIssues(
            mk('L', 'lesson', 'درس', extra: {'masteryPercent': 50})),
        isEmpty);
    expect(
        AcademyLessons.fieldIssues(
            mk('F', 'field', 'مجال', extra: {'masteryPercent': 999})),
        isEmpty);
  });

  test('a lesson needs a mastery mark before publishing', () {
    expect(AcademyLessons.publishIssues(mk('L', 'lesson', 'درس')),
        ['حدد علامة الإتقان للدرس (1–100) قبل النشر']);
    expect(
        AcademyLessons.publishIssues(
            mk('L', 'lesson', 'درس', extra: {'masteryPercent': 80})),
        isEmpty);
    expect(AcademyLessons.publishIssues(mk('F', 'field', 'مجال')), isEmpty);
  });

  test('a new lesson starts at content version 1', () {
    final next = mk('L', 'lesson', 'درس');
    expect(AcademyLessons.stampVersion(null, next)['contentVersion'], 1);
  });

  test('the content version rises only when learner-facing content changes',
      () {
    final old =
        mk('L', 'lesson', 'درس', body: 'أ', extra: {'contentVersion': 3});
    final edited = {...old, 'body': 'ب'};
    expect(AcademyLessons.stampVersion(old, edited)['contentVersion'], 4);
    final unchanged = {...old};
    expect(AcademyLessons.stampVersion(old, unchanged)['contentVersion'], 3);
    final masteryOnly = {...old, 'masteryPercent': 70};
    expect(AcademyLessons.stampVersion(old, masteryOnly)['contentVersion'], 3);
  });

  test('a non-lesson node passes through the version stamp untouched', () {
    final field = mk('F', 'field', 'مجال');
    expect(
        AcademyLessons.stampVersion(null, field).containsKey('contentVersion'),
        isFalse);
  });

  test('the sector of a node is its top-most field ancestor', () {
    final byId = {
      for (final n in [
        mk('F', 'field', 'مجال'),
        mk('T', 'track', 'مسار', parentId: 'F'),
        mk('L', 'lesson', 'درس', parentId: 'T'),
        mk('X', 'lesson', 'درس منفرد'),
      ])
        n['id'] as String: n,
    };
    expect(AcademyLessons.fieldOf('L', byId), 'F');
    expect(AcademyLessons.fieldOf('T', byId), 'F');
    expect(AcademyLessons.fieldOf('F', byId), 'F');
    expect(AcademyLessons.fieldOf('X', byId), isNull);
  });

  test('duration bands: short up to 15, medium 16 to 45, long above 45', () {
    expect(AcademyLessons.inDurationBand(15, 'short'), isTrue);
    expect(AcademyLessons.inDurationBand(16, 'short'), isFalse);
    expect(AcademyLessons.inDurationBand(16, 'medium'), isTrue);
    expect(AcademyLessons.inDurationBand(45, 'medium'), isTrue);
    expect(AcademyLessons.inDurationBand(46, 'medium'), isFalse);
    expect(AcademyLessons.inDurationBand(46, 'long'), isTrue);
    expect(AcademyLessons.inDurationBand(null, 'short'), isFalse);
    expect(AcademyLessons.inDurationBand(30, 'all'), isTrue);
  });

  test('the sector and duration filters narrow the visible list together', () {
    final nodes = [
      mk('F1', 'field', 'شبكات', status: 'published'),
      mk('F2', 'field', 'أمن', status: 'published'),
      mk('L1', 'lesson', 'درس قصير',
          parentId: 'F1', minutes: 10, status: 'published'),
      mk('L2', 'lesson', 'درس طويل',
          parentId: 'F2', minutes: 50, status: 'published'),
      mk('L3', 'lesson', 'درس في شبكات طويل',
          parentId: 'F1', minutes: 50, status: 'published'),
    ];
    Set<String> ids(List<Map<String, dynamic>> rows) =>
        rows.map((n) => n['id'] as String).toSet();
    expect(ids(AcademyCurriculum.filter(nodes, editor: true, fieldId: 'F1')),
        {'F1', 'L1', 'L3'});
    expect(
        ids(AcademyCurriculum.filter(nodes, editor: true, duration: 'short')),
        {'L1'});
    expect(
        ids(AcademyCurriculum.filter(nodes,
            editor: true, fieldId: 'F1', duration: 'long')),
        {'L3'});
    // F2 is its own sector and lasts 30 minutes (medium); L2 lasts 50, so it is excluded.
    expect(
        ids(AcademyCurriculum.filter(nodes,
            editor: true, fieldId: 'F2', duration: 'medium')),
        {'F2'});
  });
}
