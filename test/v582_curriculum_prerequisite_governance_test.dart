import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_prerequisite_governance.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  Map<String, dynamic> node(String id, String type, String? parent) =>
      AcademyCurriculum.create(
          id: id, type: type, title: id, parentId: parent, now: now);
  test('dependency order and transitive impact are stable', () {
    final nodes = [
      node('f', 'field', null),
      node('d', 'discipline', 'f'),
      node('t', 'track', 'd'),
      node('p', 'program', 't'),
      node('c', 'course', 'p'),
      node('u', 'unit', 'c'),
      node('a', 'lesson', 'u'),
      node('b', 'lesson', 'u'),
      node('s', 'skill', 'b')
    ];
    final links = [
      {'id': 'ab', 'beforeId': 'a', 'afterId': 'b'},
      {'id': 'bs', 'beforeId': 'b', 'afterId': 's'},
    ];
    expect(
        CurriculumPrerequisiteGovernance.dependencyOrder(
            nodes: nodes, links: links),
        ['a', 'b', 's']);
    expect(
        CurriculumPrerequisiteGovernance.affectedDependents(
            id: 'a', nodes: nodes, links: links),
        ['b', 's']);
    expect(
        CurriculumPrerequisiteGovernance.unpublishedRequirements(
            id: 's', nodes: nodes, links: links),
        ['a', 'b']);
    expect(
        CurriculumPrerequisiteGovernance.affectedDependents(
            id: 'a', nodes: nodes, links: links, publishedOnly: true),
        isEmpty);
  });
  test('unknown IDs and malformed links fail closed', () {
    final nodes = [node('f', 'field', null)];
    expect(
        () => CurriculumPrerequisiteGovernance.affectedDependents(
            id: 'missing', nodes: nodes, links: []),
        throwsArgumentError);
    expect(
        () => CurriculumPrerequisiteGovernance.dependencyOrder(
                nodes: nodes,
                links: [
                  {'id': 'x', 'beforeId': 'f', 'afterId': 'f'}
                ]),
        throwsFormatException);
  });
}
