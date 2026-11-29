import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_domains.dart';

Map<String, dynamic> item(String id, String type, String title, DateTime at,
        {String? parentId,
        String status = 'draft',
        bool archived = false,
        String outcome = ''}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          outcome: outcome,
          now: at),
      'status': status,
      'archived': archived
    };

void main() {
  final t0 = DateTime.utc(2026, 11, 1);

  test('indicators count live records only and report orphans', () {
    final nodes = [
      item('a', 'field', 'مجال أ', t0, status: 'approved'),
      item('b', 'field', 'مجال ب', t0),
      item('c', 'lesson', 'درس ج', t0,
          parentId: 'missing', outcome: 'يصف الطالب الفكرة'),
      item('d', 'lesson', 'درس د', t0),
      item('e', 'track', 'مسار هـ', t0, status: 'published'),
      item('f', 'field', 'مجال و', t0, status: 'published', archived: true),
    ];
    expect(AcademyDomains.indicators(nodes, []), {
      // Live: a b c d e; reviewed = a (approved) + e (published) = 2/5.
      'total': 5, 'reviewedPercent': 40, 'outcomePercent': 50,
      'publishedTracks': 1, 'orphans': 1, 'circularLinks': 0,
    });
  });

  test('each link that closes a prerequisite cycle is counted', () {
    final nodes = [
      item('l1', 'lesson', 'درس أ', t0),
      item('l2', 'lesson', 'درس ب', t0)
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'l1', 'afterId': 'l2'},
      {'id': 'k2', 'beforeId': 'l2', 'afterId': 'l1'},
    ];
    expect(AcademyDomains.indicators(nodes, links)['circularLinks'], 2);
  });

  test(
      'merging lessons redirects a prerequisite that pointed at a dropped lesson',
      () {
    final nodes = [
      item('f', 'field', 'مجال', t0),
      item('d', 'discipline', 'تخصص', t0, parentId: 'f'),
      item('t', 'track', 'مسار', t0, parentId: 'd'),
      item('p', 'program', 'برنامج', t0, parentId: 't'),
      item('c', 'course', 'دورة', t0, parentId: 'p'),
      item('u', 'unit', 'وحدة', t0, parentId: 'c'),
      item('l1', 'lesson', 'درس', t0, parentId: 'u'),
      item('l1b', 'lesson', 'درس', t0.add(const Duration(days: 1)),
          parentId: 'u'),
      item('l2', 'lesson', 'درس ثان', t0, parentId: 'u'),
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'l1b', 'afterId': 'l2'}
    ];
    final result = AcademyDomains.mergeGroup(
        nodes: nodes, links: links, group: ['l1', 'l1b']);
    expect(result.links, hasLength(1));
    expect(result.links.first['beforeId'], 'l1');
    expect(result.links.first['afterId'], 'l2');
    expect(AcademyCurriculum.validateAll(result.nodes, result.links), isEmpty);
  });
}
