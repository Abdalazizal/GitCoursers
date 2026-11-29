import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);
  test('إنشاء وتحرير القالب مع حفظ معرّفه والإصدار', () {
    final original = KnowledgeTemplates.create(
        id: 'own', title: 'تقرير', markdown: '## ملاحظات', now: now);
    final edited = KnowledgeTemplates.update(original,
        title: 'تقرير علمي',
        markdown: '## خلاصة',
        description: 'قالب مخصص',
        now: now.add(const Duration(hours: 1)));
    expect(edited['id'], original['id']);
    expect(edited['version'], 2);
    expect(edited['markdown'], '## خلاصة');
    expect(KnowledgeTemplates.validate([edited]), isEmpty);
    expect(original['markdown'], '## ملاحظات');
  });
  test('التحقق من التكرارات والنصوص الخالية وعمليات الفرز', () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: '## مهم', now: now);
    expect(KnowledgeTemplates.validate([row, row]), isNotEmpty);
    expect(() => KnowledgeTemplates.create(id: 'x', title: ' ', markdown: 'a'),
        throwsFormatException);
    expect(KnowledgeTemplates.filter([row], query: 'درس').length, 1);
    expect(KnowledgeTemplates.filter([row], archived: true), isEmpty);
  });
}
