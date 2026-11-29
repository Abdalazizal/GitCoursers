import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_workspace_merge.dart';

void main() {
  Map<String, dynamic> field(String id, String title) =>
      AcademyCurriculum.create(
          id: id,
          type: 'field',
          title: title,
          durationSeconds: 1,
          now: DateTime.utc(2026, 1, 1));
  AcademyImport bundle(List<Map<String, dynamic>> nodes) =>
      AcademyImport(nodes: nodes, links: []);
  test('remote-only changes pull without losing untouched local drafts', () {
    final before = bundle([field('field_a', 'A')]);
    final local = bundle([field('field_a', 'A'), field('field_b', 'B')]);
    final cloud = bundle([field('field_a', 'A'), field('field_c', 'C')]);
    final result = CurriculumWorkspaceMerge.merge(before, local, cloud);
    expect(result.safe, isTrue);
    expect(result.bundle.nodes.map((e) => e['id']).toSet(),
        {'field_a', 'field_b', 'field_c'});
  });
  test('conflicting updates never silently pick one side', () {
    final before = bundle([field('field_a', 'A')]);
    final local = bundle([field('field_a', 'محلي')]);
    final cloud = bundle([field('field_a', 'سحابي')]);
    final result = CurriculumWorkspaceMerge.merge(before, local, cloud);
    expect(result.safe, isFalse);
    expect(result.conflicts, ['node:field_a']);
    final chosen = CurriculumWorkspaceMerge.merge(before, local, cloud,
        choices: {'node:field_a': 'cloud'});
    expect(chosen.safe, isTrue);
    expect(chosen.bundle.nodes.single['title'], 'سحابي');
  });
  test('a deletion and concurrent modification conflict', () {
    final before = bundle([field('field_a', 'A')]);
    final local = bundle([]);
    final cloud = bundle([field('field_a', 'تم تعديل العنوان')]);
    expect(CurriculumWorkspaceMerge.merge(before, local, cloud).conflicts,
        ['node:field_a']);
  });
}
