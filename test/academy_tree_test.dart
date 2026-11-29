import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_tree.dart';

Map<String, dynamic> item(String id, String type, String title,
        {String? parentId, String status = 'draft'}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          now: DateTime.utc(2026, 11, 1)),
      'status': status
    };

void main() {
  final field = item('f', 'field', 'مجال الشبكات');
  final discipline = item('d', 'discipline', 'تخصص', parentId: 'f');
  final track = item('t', 'track', 'مسار', parentId: 'd');
  final otherField = item('g', 'field', 'مجال آخر');
  final chain = [field, discipline, track, otherField];
  final byId = {for (final n in chain) n['id'].toString(): n};

  test('tags are trimmed, unique, at most 40 characters and at most 10 kept',
      () {
    final raw = [
      '  شبكات ',
      '',
      'شبكات',
      'س' * 41,
      5,
      ...List.generate(12, (i) => 'وسم$i')
    ];
    final tags = AcademyTree.cleanTags(raw);
    expect(tags.first, 'شبكات');
    expect(tags, hasLength(AcademyTree.maxTags));
    expect(AcademyTree.cleanTags('not a list'), isEmpty);
  });

  test('breadcrumb runs from the root to the item', () {
    expect(AcademyTree.pathTitles('t', byId), ['مجال الشبكات', 'تخصص', 'مسار']);
  });

  test('moving an item above one of its ancestors is refused as a cycle', () {
    expect(AcademyTree.wouldCycle('d', 't', byId), isTrue);
    expect(AcademyTree.wouldCycle('t', 'f', byId), isFalse);
    expect(
        () => AcademyTree.move(
            nodes: chain, links: [], nodeId: 'd', newParentId: 't'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('دورة'))));
  });

  test('a draft discipline moves under another field and the result validates',
      () {
    final result = AcademyTree.move(
        nodes: chain, links: [], nodeId: 'd', newParentId: 'g');
    final moved = result.nodes.firstWhere((n) => n['id'] == 'd');
    expect(moved['parentId'], 'g');
    expect(AcademyCurriculum.validateAll(result.nodes, result.links), isEmpty);
  });

  test('a published item cannot be moved until it returns to review', () {
    final published = [...chain]..[1] = {...discipline, 'status': 'published'};
    expect(
        () => AcademyTree.move(
            nodes: published, links: [], nodeId: 'd', newParentId: 'g'),
        throwsFormatException);
  });

  test('search matches an item through the titles of its ancestors', () {
    final rows =
        AcademyCurriculum.filter(chain, query: 'الشبكات', editor: true);
    expect(rows.map((n) => n['id']).toSet(), {'f', 'd', 't'});
  });
}
