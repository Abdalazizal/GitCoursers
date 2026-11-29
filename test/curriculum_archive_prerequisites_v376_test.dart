import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_publication.dart';

void main() {
  final at = DateTime.utc(2026, 11, 15);
  Map<String, dynamic> row(String id, String type, String? parentId,
          {String status = 'published'}) =>
      {
        ...AcademyCurriculum.create(
            id: id,
            type: type,
            title: 'العنصر $id',
            parentId: parentId,
            outcome: 'مخرج تعلم',
            body: 'محتوى الدرس',
            sourceRef: 'مرجع',
            now: at),
        'status': status,
      };
  List<Map<String, dynamic>> chain() {
    final types = [
      'field',
      'discipline',
      'track',
      'program',
      'course',
      'unit',
      'lesson',
      'skill'
    ];
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < types.length; i++) {
      rows.add(row(types[i], types[i], i == 0 ? null : types[i - 1]));
    }
    return rows;
  }

  test(
      'published lesson depending on prerequisite cannot remain silently orphaned',
      () {
    final nodes = chain();
    final dependent = row('lesson-b', 'lesson', 'unit');
    nodes.add(dependent);
    final links = [
      <String, dynamic>{
        'id': 'dependency',
        'beforeId': 'skill',
        'afterId': 'lesson-b',
      }
    ];
    expect(AcademyCurriculum.validateAll(nodes, links), isEmpty);
    final warnings = CurriculumPublication.archiveIssues(
        nodeId: 'skill', nodes: nodes, links: links);
    expect(warnings, hasLength(1));
    expect(warnings.single, contains('lesson-b'));
    // The author may explicitly withdraw the dependent first.
    nodes.last['status'] = 'approved';
    expect(
        CurriculumPublication.archiveIssues(
            nodeId: 'skill', nodes: nodes, links: links),
        isEmpty);
  });

  test(
      'published dependent requires withdrawal before changing its prerequisites',
      () {
    final nodes = chain();
    expect(
        CurriculumPublication.linkEditIssues(
            dependentId: 'lesson', nodes: nodes),
        isNotEmpty);
    nodes.where((n) => n['id'] == 'lesson').single['status'] = 'approved';
    expect(
        CurriculumPublication.linkEditIssues(
            dependentId: 'lesson', nodes: nodes),
        isEmpty);
    expect(
        CurriculumPublication.linkEditIssues(
            dependentId: 'nonexistent', nodes: nodes),
        isNotEmpty);
  });

  test('archived dependent does not block, missing target does block', () {
    final nodes = chain();
    nodes.add(row('lesson-b', 'lesson', 'unit'));
    nodes.last['archived'] = true;
    final links = [
      <String, dynamic>{
        'id': 'dependency',
        'beforeId': 'skill',
        'afterId': 'lesson-b',
      }
    ];
    expect(
        CurriculumPublication.archiveIssues(
            nodeId: 'skill', nodes: nodes, links: links),
        isEmpty);
    expect(
        CurriculumPublication.archiveIssues(
            nodeId: 'missing', nodes: nodes, links: links),
        isNotEmpty);
  });
}
