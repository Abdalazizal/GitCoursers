import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_presentation.dart';

// A learner sees a lesson only when it and every ancestor are published and not archived.
Map<String, dynamic> node(String id, String type,
        {String? parentId,
        String status = 'published',
        bool archived = false,
        String body = ''}) =>
    {
      'id': id,
      'type': type,
      'title': id,
      'parentId': parentId,
      'status': status,
      'archived': archived,
      'body': body,
    };

void main() {
  final chain = [
    node('F', 'field'),
    node('D', 'discipline', parentId: 'F'),
    node('T', 'track', parentId: 'D'),
    node('P', 'program', parentId: 'T'),
    node('C', 'course', parentId: 'P'),
    node('U', 'unit', parentId: 'C'),
  ];

  test('only visible lessons with text appear as presentations', () {
    final nodes = [
      ...chain,
      node('L1', 'lesson', parentId: 'U', body: 'فقرة أ\n\nفقرة ب'),
      node('L2', 'lesson', parentId: 'U', body: '   '),
      node('L3', 'lesson', parentId: 'U', status: 'draft', body: 'مسودة'),
      node('L4', 'lesson', parentId: 'U', archived: true, body: 'مؤرشف'),
    ];
    expect(
        [for (final l in LessonPresentation.lessons(nodes)) l['id']], ['L1']);
  });

  test('slides come from the visible lesson; a hidden lesson is refused', () {
    final nodes = [
      ...chain,
      node('L1', 'lesson', parentId: 'U', body: 'فقرة أ\n\nفقرة ب'),
      node('L3', 'lesson', parentId: 'U', status: 'draft', body: 'مسودة'),
    ];
    expect(LessonPresentation.slides('L1', nodes), ['فقرة أ', 'فقرة ب']);
    expect(() => LessonPresentation.slides('L3', nodes), throwsStateError);
  });

  test(
      'a lesson under an unpublished unit is hidden even when the lesson itself is published',
      () {
    final nodes = [
      ...chain.map((n) => n['id'] == 'U' ? {...n, 'status': 'draft'} : n),
      node('L1', 'lesson', parentId: 'U', body: 'فقرة أ'),
    ];
    expect(LessonPresentation.lessons(nodes), isEmpty);
    expect(() => LessonPresentation.slides('L1', nodes), throwsStateError);
  });
}
