import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

Map<String, dynamic> node(String id, String type, String title,
        {String? parentId, bool archived = false, String status = 'draft'}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          now: DateTime.utc(2026, 11, 1)),
      'archived': archived,
      'status': status
    };

void main() {
  final nodes = [
    node('F', 'field', 'مجال'),
    node('D', 'discipline', 'تخصص', parentId: 'F'),
    node('T', 'track', 'مسار', parentId: 'D'),
    node('P', 'program', 'برنامج', parentId: 'T'),
    node('C', 'course', 'دورة', parentId: 'P'),
    node('U', 'unit', 'وحدة', parentId: 'C'),
    node('L1', 'lesson', 'درس أ', parentId: 'U'),
    node('L2', 'lesson', 'درس ب', parentId: 'U'),
    node('S1', 'skill', 'مهارة', parentId: 'L1'),
    node('OC', 'course', 'دورة أخرى', parentId: 'P'),
    node('OU', 'unit', 'وحدة أخرى', parentId: 'OC'),
    node('X', 'lesson', 'درس خارجي', parentId: 'OU'),
  ];
  final links = [
    {'id': 'k1', 'beforeId': 'L1', 'afterId': 'L2'},
    {'id': 'k2', 'beforeId': 'X', 'afterId': 'L1'},
  ];

  test('a copy is a new draft with new IDs and keeps only internal links', () {
    final result = AcademyCourse.copyCourse(
        nodes: nodes, links: links, courseId: 'C', idPrefix: 'cp1');
    final byId = {for (final n in result.nodes) n['id']: n};
    expect(byId['cp1-C']?['title'], 'نسخة من دورة');
    expect(byId['cp1-C']?['status'], 'draft');
    expect(byId['cp1-C']?['parentId'], 'P');
    expect(byId['cp1-U']?['parentId'], 'cp1-C');
    expect(byId['cp1-L1']?['parentId'], 'cp1-U');
    expect(byId['cp1-S1']?['parentId'], 'cp1-L1');
    expect(result.links, hasLength(3));
    expect(
        result.links.where(
            (l) => l['beforeId'] == 'cp1-L1' && l['afterId'] == 'cp1-L2'),
        hasLength(1));
    expect(result.links.any((l) => l['id'] == 'cp1-k2'), isFalse);
    expect(AcademyCurriculum.validateAll(result.nodes, result.links), isEmpty);
  });

  test('the original course is left unchanged by copying', () {
    final result = AcademyCourse.copyCourse(
        nodes: nodes, links: links, courseId: 'C', idPrefix: 'cp1');
    final original = result.nodes.firstWhere((n) => n['id'] == 'C');
    expect(original['title'], 'دورة');
    expect(original['parentId'], 'P');
  });

  test(
      'progress rows for an existing lesson are not orphaned, but a missing lesson is reported',
      () {
    final rows = [
      {'id': 'L1', 'status': 2}
    ];
    expect(AcademyCourse.orphanProgress(nodes, rows), isEmpty);
    final withoutL1 = nodes.where((n) => n['id'] != 'L1').toList();
    expect(AcademyCourse.orphanProgress(withoutL1, rows), ['L1']);
  });

  test('archiving a lesson keeps its progress record valid', () {
    final archived = [
      for (final n in nodes)
        if (n['id'] == 'L2') {...n, 'archived': true} else n
    ];
    expect(
        AcademyCourse.orphanProgress(archived, [
          {'id': 'L2', 'status': 2}
        ]),
        isEmpty);
  });

  test('a course needs a lesson before it can be published', () {
    final empty = [node('C2', 'course', 'دورة فارغة')];
    expect(AcademyCourse.publishIssues(empty.first, empty),
        ['أضف درساً واحداً على الأقل قبل نشر الدورة']);
    expect(
        AcademyCourse.publishIssues(
            nodes.firstWhere((n) => n['id'] == 'C'), nodes),
        isEmpty);
  });
}
