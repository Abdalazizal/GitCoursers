import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';

Map<String, dynamic> mk(String id, String type, String title,
    {Map<String, dynamic> extra = const {}, String status = 'published'}) {
  final base = AcademyCurriculum.create(
      id: id, type: type, title: title, now: DateTime.utc(2026, 11, 1));
  return {...base, 'status': status, ...extra};
}

Set<String> ids(List<Map<String, dynamic>> rows) =>
    rows.map((n) => n['id'] as String).toSet();

void main() {
  test('author is optional text of at most 80 characters on content types only',
      () {
    expect(AcademyLessons.metaIssues(mk('L', 'lesson', 'درس')), isEmpty);
    expect(
        AcademyLessons.metaIssues(
            mk('L', 'lesson', 'درس', extra: {'author': 'أحمد'})),
        isEmpty);
    expect(
        AcademyLessons.metaIssues(
            mk('L', 'lesson', 'درس', extra: {'author': 'x' * 81})).length,
        1);
    expect(
        AcademyLessons.metaIssues(
            mk('F', 'field', 'مجال', extra: {'author': 'x' * 81})),
        isEmpty);
  });

  test('level must be empty or one of the three known levels', () {
    expect(
        AcademyLessons.metaIssues(
            mk('L', 'lesson', 'درس', extra: {'level': 'advanced'})),
        isEmpty);
    expect(
        AcademyLessons.metaIssues(
            mk('L', 'lesson', 'درس', extra: {'level': ''})),
        isEmpty);
    expect(
        AcademyLessons.metaIssues(
            mk('L', 'lesson', 'درس', extra: {'level': 'expert'})).length,
        1);
    expect(AcademyLessons.levelLabel('intermediate'), 'متوسط');
    expect(AcademyLessons.levelLabel('expert'), 'غير محدد');
  });

  test('a lesson may link only to a live skill of the same curriculum', () {
    final nodes = [
      mk('S1', 'skill', 'تحليل'),
      mk('S2', 'skill', 'قديمة', extra: {'archived': true}),
      mk('F', 'field', 'مجال'),
      mk('L1', 'lesson', 'درس', extra: {'linkedSkillId': 'S1'}),
    ];
    expect(AcademyLessons.linkIssues(nodes[3], nodes), isEmpty);
    expect(
        AcademyLessons.linkIssues(
                mk('L2', 'lesson', 'درس', extra: {'linkedSkillId': 'S2'}),
                nodes)
            .length,
        1);
    expect(
        AcademyLessons.linkIssues(
                mk('L3', 'lesson', 'درس', extra: {'linkedSkillId': 'F'}), nodes)
            .length,
        1);
    expect(
        AcademyLessons.linkIssues(
                mk('L4', 'lesson', 'درس', extra: {'linkedSkillId': 'missing'}),
                nodes)
            .length,
        1);
    expect(
        AcademyLessons.linkIssues(mk('L5', 'lesson', 'درس'), nodes), isEmpty);
  });

  test('the author filter matches a normalised part of the name', () {
    final nodes = [
      mk('L1', 'lesson', 'أ',
          extra: {'author': 'أحمد الشامي', 'level': 'beginner'}),
      mk('L2', 'lesson', 'ب', extra: {'author': 'سارة', 'level': 'advanced'}),
      mk('L3', 'lesson', 'ج', extra: {'author': 'أحمد', 'level': 'advanced'}),
    ];
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, author: 'احمد')),
        {'L1', 'L3'});
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, author: 'الشامي')),
        {'L1'});
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, author: '  ')),
        {'L1', 'L2', 'L3'});
  });

  test(
      'the level and skill filters narrow the list, and combine with the author filter',
      () {
    final nodes = [
      mk('S1', 'skill', 'تحليل'),
      mk('L1', 'lesson', 'أ', extra: {
        'author': 'أحمد',
        'level': 'beginner',
        'linkedSkillId': 'S1'
      }),
      mk('L2', 'lesson', 'ب', extra: {'author': 'سارة', 'level': 'advanced'}),
      mk('L3', 'lesson', 'ج', extra: {
        'author': 'أحمد',
        'level': 'advanced',
        'linkedSkillId': 'S1'
      }),
    ];
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, level: 'advanced')),
        {'L2', 'L3'});
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, skillId: 'S1')),
        {'L1', 'L3'});
    expect(
        ids(AcademyCurriculum.filter(nodes,
            type: 'lesson', editor: true, author: 'احمد', level: 'advanced')),
        {'L3'});
  });

  test('author text also feeds the free-text search', () {
    final nodes = [
      mk('L1', 'lesson', 'درس عام', extra: {'author': 'سارة'})
    ];
    expect(ids(AcademyCurriculum.filter(nodes, editor: true, query: 'سارة')),
        {'L1'});
  });
}
