import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_tree.dart';
import 'package:smart_horizons_academy/core/academy/academy_units.dart';

Map<String, dynamic> node(String id, String type, String title,
    {String? parentId, int? sortOrder, String status = 'draft'}) {
  final item = {
    ...AcademyCurriculum.create(
        id: id,
        type: type,
        title: title,
        parentId: parentId,
        now: DateTime.utc(2026, 11, 1)),
    'status': status
  };
  if (sortOrder != null) item['sortOrder'] = sortOrder;
  return item;
}

void main() {
  List<Map<String, dynamic>> units() => [
        node('C', 'course', 'دورة'),
        node('A', 'unit', 'أ', parentId: 'C', sortOrder: 0),
        node('B', 'unit', 'ب', parentId: 'C', sortOrder: 1),
        node('K', 'unit', 'ك', parentId: 'C', sortOrder: 2),
      ];

  String orderOf(List<Map<String, dynamic>> nodes) {
    final list = nodes.where((n) => n['type'] == 'unit').toList()
      ..sort(AcademyUnits.compareOrder);
    return list.map((n) => n['id']).join(',');
  }

  test('moving a unit up renumbers its siblings and keeps the others in order',
      () {
    final next = AcademyUnits.shift(units(), 'B', -1);
    expect(orderOf(next), 'B,A,K');
    final byId = {for (final n in next) n['id']: n};
    expect(byId['B']?['sortOrder'], 0);
    expect(byId['A']?['sortOrder'], 1);
    expect(byId['K']?['sortOrder'], 2);
  });

  test('the first unit cannot move up and the last cannot move down', () {
    expect(() => AcademyUnits.shift(units(), 'A', -1), throwsFormatException);
    expect(() => AcademyUnits.shift(units(), 'K', 1), throwsFormatException);
  });

  test('a moved unit keeps its position and its lessons links', () {
    final nodes = [
      node('F', 'field', 'مجال'),
      node('D', 'discipline', 'تخصص', parentId: 'F'),
      node('T', 'track', 'مسار', parentId: 'D'),
      node('P', 'program', 'برنامج', parentId: 'T'),
      node('C', 'course', 'دورة', parentId: 'P'),
      node('C2', 'course', 'دورة ثانية', parentId: 'P'),
      node('U', 'unit', 'وحدة', parentId: 'C', sortOrder: 3),
      node('L1', 'lesson', 'درس أ', parentId: 'U'),
      node('L2', 'lesson', 'درس ب', parentId: 'U'),
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'L1', 'afterId': 'L2'}
    ];
    final moved = AcademyTree.move(
        nodes: nodes, links: links, nodeId: 'U', newParentId: 'C2');
    final unit = moved.nodes.firstWhere((n) => n['id'] == 'U');
    expect(unit['parentId'], 'C2');
    expect(unit['sortOrder'], 3);
    expect(moved.links, links);
  });

  test('a unit needs a lesson before publishing', () {
    final empty = [node('U', 'unit', 'وحدة فارغة', parentId: 'C')];
    expect(AcademyUnits.publishIssues(empty.first, empty),
        ['أضف درساً واحداً على الأقل قبل نشر الوحدة']);
  });

  test(
      'field checks reject a bad order, a long assessment name and a bad threshold',
      () {
    final bad = {
      ...node('U', 'unit', 'وحدة', parentId: 'C'),
      'sortOrder': -1,
      'completionPercent': 150,
      'finalAssessment': 'س' * 121
    };
    final issues = AcademyCurriculum.validateNodes([bad]);
    expect(
        issues,
        containsAll([
          'ترتيب الوحدة غير صالح: U',
          'نسبة إكمال الوحدة غير صالحة: U',
          'اسم الاختبار الختامي غير صالح: U'
        ]));
  });
}
