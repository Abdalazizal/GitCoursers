// Acceptance test for portfolio system section_02_item_02 «الأقسام التعليمية».
// Acceptance line: «نقل الفرع لا يكسر روابط الدورات والطلاب».
// The other section 02 lines are proven by existing tests listed in
// assets/data/portfolio_acceptance_first50.json.
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_tree.dart';

void main() {
  group(
      'section_02_item_02 الأقسام التعليمية: نقل الفرع لا يكسر روابط الدورات والطلاب',
      () {
    final at = DateTime.utc(2026, 12, 8);
    Map<String, dynamic> item(String id, String type, String? parent) =>
        AcademyCurriculum.create(
            id: id,
            type: type,
            title: 'عنوان $id',
            parentId: parent,
            body: 'نص',
            outcome: 'هدف',
            now: at);

    // f > d > t > p > c > u > w > (L0, L1), plus a second field g.
    final nodes = [
      item('f', 'field', null),
      item('d', 'discipline', 'f'),
      item('t', 'track', 'd'),
      item('p', 'program', 't'),
      item('c', 'course', 'p'),
      item('u', 'unit', 'c'),
      item('w', 'week', 'u'),
      item('L0', 'lesson', 'w'),
      item('L1', 'lesson', 'w'),
      item('g', 'field', null),
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'L0', 'afterId': 'L1'}
    ];
    final progress = [
      {'id': 'L0', 'status': 2},
      {'id': 'L1', 'status': 1},
    ];

    test(
        'moving a discipline keeps its courses, lessons, prerequisites and learner progress linked',
        () {
      expect(AcademyCurriculum.validateAll(nodes, links), isEmpty);
      final moved = AcademyTree.move(
          nodes: nodes, links: links, nodeId: 'd', newParentId: 'g', now: at);

      expect(moved.nodes.firstWhere((n) => n['id'] == 'd')['parentId'], 'g');
      // Only the moved branch root changes; every id and lower parent stays.
      for (final before in nodes.where((n) => n['id'] != 'd')) {
        final after = moved.nodes.firstWhere((n) => n['id'] == before['id']);
        expect(after, before, reason: '${before['id']}');
      }
      expect(moved.links, links);
      expect(AcademyCurriculum.validateAll(moved.nodes, moved.links), isEmpty);
      expect(AcademyCourse.orphanProgress(moved.nodes, progress), isEmpty);
      final byId = {for (final n in moved.nodes) n['id'].toString(): n};
      expect(AcademyTree.pathTitles('L1', byId).first, 'عنوان g');
    });

    test(
        'a published branch is not moved, so its learners are never re-parented',
        () {
      final published = [
        for (final n in nodes)
          if (n['id'] == 'd') {...n, 'status': 'published'} else n
      ];
      expect(
          () => AcademyTree.move(
              nodes: published, links: links, nodeId: 'd', newParentId: 'g'),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('اسحب العنصر المنشور إلى المراجعة أولاً'))));
    });
  });
}
