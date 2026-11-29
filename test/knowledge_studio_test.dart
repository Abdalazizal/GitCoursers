import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final at = DateTime.utc(2026, 11, 14, 10);
  Map<String, dynamic> doc() => KnowledgeStudio.create(
      id: 'note_1',
      title: ' ملخص الفيزياء ',
      markdown: 'قانون أوم: V=IR',
      sourceRef: 'كتاب الفيزياء، صفحة 8',
      folder: 'علوم',
      tags: ['فيزياء', ' الفيزياء ', 'علوم'],
      now: at);

  test('ينشئ ملخصاً مع مصدر ووسوم سليمة', () {
    final d = doc();
    expect(d['title'], 'ملخص الفيزياء');
    expect(d['version'], 1);
    expect(KnowledgeStudio.validate([d]), isEmpty);
    expect((d['tags'] as List).length, 3);
    expect(KnowledgeStudio.exportDocument(d), contains('صفحة 8'));
  });

  test('تحرير واستعادة الإصدار القديم دون إتلاف الحالي', () {
    final old = doc();
    final updated = KnowledgeStudio.revise(old,
        title: 'نسخة ثانية',
        markdown: 'شرح جديد',
        folder: 'علوم',
        tags: ['فيزياء'],
        sourceRef: 'كتاب الفيزياء، ص 10',
        now: at.add(const Duration(hours: 1)));
    expect(updated['version'], 2);
    expect(
        (updated['revisions'] as List).single['markdown'], 'قانون أوم: V=IR');
    final restored = KnowledgeStudio.restore(updated, 1,
        now: at.add(const Duration(hours: 2)));
    expect(restored['version'], 3);
    expect(restored['markdown'], 'قانون أوم: V=IR');
    expect((restored['revisions'] as List).length, 2);
    expect(KnowledgeStudio.validate([restored]), isEmpty);
  });

  test('البحث العربي والمجلد والأرشفة تعمل معاً', () {
    final d = doc();
    expect(KnowledgeStudio.search([d], query: 'قانون اوم').length, 1);
    expect(KnowledgeStudio.search([d], folder: 'غير موجود'), isEmpty);
    expect(KnowledgeStudio.search([d], tag: 'فيزياء').length, 1);
    final archived = {...d, 'archived': true};
    expect(KnowledgeStudio.search([archived]), isEmpty);
    expect(KnowledgeStudio.search([archived], archived: true).length, 1);
  });

  test('يرفض المكرر والمحتوى الطويل والإصدارات المتضاربة', () {
    final d = doc();
    expect(
        KnowledgeStudio.validate([
          d,
          {...d}
        ]),
        isNotEmpty);
    expect(
        KnowledgeStudio.validate([
          {...d, 'markdown': List.filled(100001, 'a').join()}
        ]),
        isNotEmpty);
    expect(
        KnowledgeStudio.validate([
          {
            ...d,
            'revisions': [
              {
                'version': 1,
                'title': 'س',
                'markdown': 'ن',
                'folder': 'علوم',
                'tags': <String>[],
                'sourceRef': '',
                'updatedAt': at.toIso8601String()
              }
            ]
          }
        ]),
        isNotEmpty);
  });

  test('النسخة الاحتياطية تتحقق من محتوى الملخصات الجديدة', () {
    final encoded = WorkspaceBackupCodec.encode({
      KnowledgeStudio.key: [doc()]
    }, exportedAt: at);
    final decoded = WorkspaceBackupCodec.decode(encoded, [KnowledgeStudio.key]);
    expect(decoded[KnowledgeStudio.key]!.single['version'], 1);
    final invalid = WorkspaceBackupCodec.encode({
      KnowledgeStudio.key: [
        {...doc(), 'title': ''},
      ]
    }, exportedAt: at);
    expect(() => WorkspaceBackupCodec.decode(invalid, [KnowledgeStudio.key]),
        throwsFormatException);
  });
}
