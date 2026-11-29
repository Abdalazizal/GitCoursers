import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final at = DateTime.utc(2026, 11, 15);
  Map<String, dynamic> note(String id, String title) => KnowledgeStudio.create(
      id: id, title: title, markdown: 'محتوى موثق', now: at);

  test('استيراد JSON الفعلي يعيد السجلات المطابقة للبنية دون تغييرها', () {
    final docs = [note('a', 'الأول'), note('b', 'الثاني')];
    final exported = KnowledgeStudio.exportJson(docs);
    final parsed = KnowledgeStudio.readJson(exported);
    expect(parsed.length, 2);
    expect(parsed.first['id'], 'a');
    expect(KnowledgeStudio.validate(parsed), isEmpty);
  });

  test('دمج يحفظ المحلي ويظهر الخلاف بالمعرف دون استبدال صامت', () {
    final local = [note('same', 'نسختي المحلية')];
    final incoming = [note('same', 'نسخة أخرى'), note('added', 'جديد')];
    final plan = KnowledgeStudio.previewImport(local, incoming);
    expect(plan.added, 1);
    expect(plan.conflictIds, ['same']);
    expect(plan.merged.length, 2);
    expect(plan.merged.first['title'], 'نسختي المحلية');
    expect(plan.merged.last['id'], 'added');
    final repeat = KnowledgeStudio.previewImport(plan.merged, incoming);
    expect(repeat.added, 0);
    expect(repeat.identical, 1);
    expect(repeat.conflictIds, ['same']);
  });

  test('يرفض ملفاً خبيثاً أو غير متطابق أو ذا معرّفات مكررة', () {
    expect(
        () => KnowledgeStudio.readJson('{"format":"unknown","documents":[]}'),
        throwsFormatException);
    expect(() => KnowledgeStudio.readJson('[]'), throwsFormatException);
    final duplicate = KnowledgeStudio.exportJson([note('one', 'أ')]);
    final wrong =
        duplicate.replaceFirst('"documents":[{', '"documents":[{"id":"one"},');
    expect(() => KnowledgeStudio.readJson(wrong), throwsFormatException);
    expect(
        () => KnowledgeStudio.readJson(
            List.filled(4 * 1024 * 1024 + 1, 'a').join()),
        throwsFormatException);
    expect(
        () => KnowledgeStudio.previewImport([note('one', 'أ')],
            [note('duplicate', 'ب'), note('duplicate', 'ج')]),
        throwsFormatException);
  });
}
