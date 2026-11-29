import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_sections.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';

void main() {
  test('moves whole existing section and keeps prefix and fenced code', () {
    const source =
        '# عنوان\nمقدمة\n## الأول\n```\n## ليس عنوانًا\n```\n## الثاني\n### فرعي\nنص';
    final p = TemplateSections.parse(source);
    expect(p.sections.length, 2);
    expect(p.reorder([0, 1], limit: 20000), source);
    final result = p.reorder([1, 0], limit: 20000);
    expect(result, startsWith('# عنوان\nمقدمة\n## الثاني'));
    expect(result, contains('## الأول\n```\n## ليس عنوانًا\n```'));
  });
  test('rejects cross-title moves, unclosed fences and invalid permutation',
      () {
    expect(() => TemplateSections.parse('## أ\n# جديد\n## ب'),
        throwsFormatException);
    expect(
        () => TemplateSections.parse('## أ\n## ب\n```'), throwsFormatException);
    final s = TemplateSections.parse('## أ\n## ب');
    expect(() => s.reorder([0, 0], limit: 20000), throwsFormatException);
  });
  test('keeps CRLF when moving final section', () {
    final p = TemplateSections.parse('## أ\r\nم\r\n## ب');
    expect(p.reorder([1, 0], limit: 20000), '## ب\r\n## أ\r\nم\r\n');
  });
  test('placeholder fill does not split UTF16 surrogate pairs', () {
    final value = '${List.filled(199, 'a').join()}😀';
    final result = KnowledgeTemplates.fill('{{حقل}}', {'حقل': value});
    expect(result.text.length, 199);
    expect(result.missing, isEmpty);
  });
  test('missing field names remain ordered and unique', () {
    expect(
        KnowledgeTemplates.fill('{{أ}} {{ب}} {{أ}}', {}).missing, ['أ', 'ب']);
  });
}
