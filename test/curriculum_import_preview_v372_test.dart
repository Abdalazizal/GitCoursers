import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

void main() {
  Map<String, dynamic> root(String name) => AcademyCurriculum.create(
      id: 'root', type: 'field', title: name, now: DateTime.utc(2026, 11, 15));
  test('يعرض تعارض تعديل عنوان منهج معرّفه ثابت ويحفظ نسخة الجهاز', () {
    final local = AcademyImport(nodes: [root('حقيقي')], links: const []);
    final incoming = AcademyImport(nodes: [
      root('متعارض'),
      AcademyCurriculum.create(
          id: 'new',
          type: 'field',
          title: 'جديد',
          now: DateTime.utc(2026, 11, 15))
    ], links: const []);
    final preview = AcademyCurriculum.previewMerge(local, incoming);
    expect(preview.newNodes, 1);
    expect(preview.conflictingNodes, ['root']);
    final merged = AcademyCurriculum.merge(local, incoming);
    expect(merged.nodes.length, 2);
    expect(merged.nodes.first['title'], 'حقيقي');
    expect(AcademyCurriculum.validateAll(merged.nodes, merged.links), isEmpty);
  });
}
