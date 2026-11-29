import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_learning_path.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';

void main() {
  Map<String, dynamic> item(String id, String type, String? parent,
          {bool archived = false}) =>
      <String, dynamic>{
        ...AcademyCurriculum.create(
            id: id,
            type: type,
            title: id,
            parentId: parent,
            body: type == 'lesson' ? 'تعلم' : '',
            outcome: {'lesson', 'skill'}.contains(type) ? 'المخرجات' : '',
            now: DateTime.utc(2026, 11, 15)),
        'status': 'published',
        'archived': archived,
      };

  List<Map<String, dynamic>> nodes() => [
        item('field', 'field', null),
        item('discipline', 'discipline', 'field'),
        item('track', 'track', 'discipline'),
        item('program', 'program', 'track'),
        item('course', 'course', 'program'),
        item('unit', 'unit', 'course'),
        item('a', 'lesson', 'unit'),
        item('b', 'lesson', 'unit'),
        item('c', 'lesson', 'unit'),
      ];

  List<Map<String, dynamic>> links() => [
        {'id': 'ab', 'beforeId': 'a', 'afterId': 'b'},
        {'id': 'bc', 'beforeId': 'b', 'afterId': 'c'},
      ];

  LessonAvailability find(List<LessonAvailability> result, String id) =>
      result.singleWhere((n) => n.id == id);

  test('ready, blocked and studied depend on persisted study progress', () {
    final ready = CurriculumLearningPath.build(
        nodes: nodes(), links: links(), progress: []);
    expect(find(ready, 'a').status, CurriculumLearningPath.ready);
    expect(find(ready, 'b').missingNames, contains('a'));
    expect(find(ready, 'c').missingNames, containsAll(['a', 'b']));
    final studied = LessonProgress.update([], 'a', 2);
    final after = CurriculumLearningPath.build(
        nodes: nodes(), links: links(), progress: studied);
    expect(find(after, 'a').status, CurriculumLearningPath.studied);
    expect(find(after, 'b').status, CurriculumLearningPath.ready);
    expect(find(after, 'c').status, CurriculumLearningPath.blocked);
    expect(find(after, 'c').missingNames, ['b']);
  });

  test('skill prerequisite cannot be treated as verified on lesson completion',
      () {
    final rows = [...nodes(), item('skill', 'skill', 'a')];
    final deps = [
      {'id': 'skill_to_b', 'beforeId': 'skill', 'afterId': 'b'},
    ];
    final progress = LessonProgress.update([], 'a', 2);
    final result = CurriculumLearningPath.build(
        nodes: rows, links: deps, progress: progress);
    expect(find(result, 'b').status, CurriculumLearningPath.blocked);
    expect(find(result, 'b').missingNames, ['skill']);
  });

  test('invalid prerequisite cycles fail closed instead of showing ready', () {
    final circular = [
      ...links(),
      {'id': 'ca', 'beforeId': 'c', 'afterId': 'a'},
    ];
    expect(
        () => CurriculumLearningPath.build(
            nodes: nodes(), links: circular, progress: []),
        throwsFormatException);
  });

  test('unpublished or archived lessons are never listed to learners', () {
    final records = [
      for (final row in nodes())
        if (row['id'] == 'b') {...row, 'status': 'draft'} else row
    ];
    final result = CurriculumLearningPath.build(
        nodes: records, links: links(), progress: []);
    expect(result.map((n) => n.id), isNot(contains('b')));
    expect(find(result, 'c').status, CurriculumLearningPath.blocked);
  });
}
