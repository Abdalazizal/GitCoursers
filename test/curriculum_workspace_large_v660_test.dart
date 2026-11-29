import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_workspace_merge.dart';

void main() {
  test(
      'legacy file import size remains bounded, verified workspace supports large safe read',
      () {
    final nodes = List.generate(450, (i) {
      final n = AcademyCurriculum.create(
          id: 'field_v660_$i',
          type: 'field',
          title: 'المجال $i',
          durationSeconds: 1,
          now: DateTime.utc(2026, 11, 22));
      n['body'] = 'أ' * 11000;
      return n;
    });
    final content = AcademyCurriculum.exportBundle(nodes, []);
    expect(content.length, greaterThan(4 * 1024 * 1024));
    expect(() => AcademyCurriculum.readBundle(content), throwsFormatException);
    final recovered =
        AcademyCurriculum.readBundle(content, maxChars: 32 * 1024 * 1024);
    expect(recovered.nodes.length, 450);
  });
  test('concurrent media linking of same node stops for human resolution', () {
    final base = AcademyCurriculum.create(
        id: 'field_01',
        type: 'field',
        title: 'علوم',
        durationSeconds: 60,
        now: DateTime.utc(2026, 11, 22));
    AcademyImport value(Map<String, dynamic> node) =>
        AcademyImport(nodes: [node], links: []);
    final b = value(base);
    final local = value({
      ...base,
      'syncAssets': [
        {'assetId': 'A'}
      ]
    });
    final remote = value({
      ...base,
      'syncAssets': [
        {'assetId': 'B'}
      ]
    });
    final planned = CurriculumWorkspaceMerge.merge(b, local, remote);
    expect(planned.safe, isFalse);
    expect(planned.conflicts, ['node:field_01']);
  });
}
