import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_section_operations.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_health.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_quality.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_preview.dart';

void main() {
  const source = '# مقدمة\nتمهيد\n## أول\n### تابع\nنص\n## ثان\nآخر';
  test('section partition preserves exact source and child headings', () {
    final m = DocumentSectionOperations.parse(source, 2);
    expect(m.compose([0, 1], limit: 1000), source);
    expect(m.sections.first.text, contains('### تابع'));
    expect(
        m.compose([1, 0], limit: 1000), startsWith('# مقدمة\nتمهيد\n## ثان'));
  });
  test('duplicate and remove explicitly with size and index guards', () {
    final m = DocumentSectionOperations.parse(source, 2);
    expect(m.compose([0, 0], limit: 1000).split('## أول').length, 3);
    expect(m.compose([], limit: 1000), m.prefix);
    expect(() => m.compose([4], limit: 1000), throwsFormatException);
    expect(() => m.compose([0], limit: 3), throwsFormatException);
  });
  test('mixed parent levels and unclosed code refuse reordering', () {
    expect(() => DocumentSectionOperations.parse('## أ\n# ب\n## ج', 2),
        throwsFormatException);
    expect(() => DocumentSectionOperations.parse('## أ\n```\n## ب', 2),
        throwsFormatException);
  });
  test('fenced headings never become sections', () {
    final m =
        DocumentSectionOperations.parse('## أ\n~~~~\n## مخفي\n~~~~\n## ب', 2);
    expect(m.sections.length, 2);
    expect(m.sections.first.text, contains('## مخفي'));
  });
  test('structural health reports duplicate and skipped levels', () {
    final h = DocumentHealth.inspect('# أ\n### ب\n### ب');
    expect(h.totalIssues, 2);
    expect(h.issues.map((e) => e.code),
        containsAll(['heading_gap', 'duplicate_heading']));
  });
  test('template audit flags repeated names and malformed markers', () {
    final q = TemplateQuality.inspect('{{اسم}} {{اسم}} {{غير مغلق');
    expect(q.fields, ['اسم']);
    expect(q.repeatedFields, 1);
    expect(q.suspiciousMarkers, 1);
  });
  test('long fences do not close on shorter fences', () {
    final blocks =
        MarkdownPreview.parse('````dart\n```\n## كود\n````\n# عنوان');
    expect(blocks.first.kind, 'code');
    expect(blocks.first.text, contains('## كود'));
    expect(blocks.last.kind, 'heading');
  });
}
