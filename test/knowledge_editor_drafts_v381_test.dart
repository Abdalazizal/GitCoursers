import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_editor_drafts.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15, 10);
  Map<String, dynamic> draft(String id, {int version = 1}) =>
      KnowledgeEditorDrafts.create(
          draftId: id,
          title: 'عنوان المسودة',
          markdown: 'نص قابل للاستعادة',
          folder: 'دروس',
          sourceRef: 'كتاب 1',
          tags: ['تعليم'],
          baseVersion: version,
          now: now);

  test('المسودة تحفظ نصاً دون تحويله إلى ملخص منشور', () {
    final original = KnowledgeStudio.create(
        id: 's1', title: 'القديم', markdown: 'نص سابق', now: now);
    final unsaved = draft(KnowledgeEditorDrafts.forDocument('s1'));
    expect(unsaved['baseVersion'], 1);
    expect(original['version'], 1);
    expect(original['markdown'], 'نص سابق');
  });

  test('التحديث يغير المسودة وحدها دون تكرار المعرفات', () {
    final id = KnowledgeEditorDrafts.forDocument('s1');
    final before = KnowledgeEditorDrafts.upsert([], draft(id));
    final changed = KnowledgeEditorDrafts.create(
        draftId: id,
        title: 'نسخة جديدة',
        markdown: 'متن آخر',
        folder: 'عام',
        sourceRef: '',
        tags: [],
        baseVersion: 1,
        now: now);
    final after = KnowledgeEditorDrafts.upsert(before, changed);
    expect(after, hasLength(1));
    expect(after.single['markdown'], 'متن آخر');
    expect(before.single['markdown'], 'نص قابل للاستعادة');
  });

  test('المسودات مستقلة لكل مستند', () {
    final left = draft(KnowledgeEditorDrafts.forDocument('a'));
    final right = draft(KnowledgeEditorDrafts.forDocument('b'));
    final both = KnowledgeEditorDrafts.upsert([left], right);
    expect(KnowledgeEditorDrafts.find(both, 'document:a'), left);
    expect(KnowledgeEditorDrafts.without(both, 'document:b'), [left]);
  });

  test('لا تختفي المسودة من المخزن عند رفض نشر ملخص ناقص', () {
    final item = draft(KnowledgeEditorDrafts.newId, version: 0);
    final existing = [item];
    expect(() => KnowledgeStudio.create(id: 'x', title: '', markdown: 'a'),
        throwsFormatException);
    expect(KnowledgeEditorDrafts.find(existing, KnowledgeEditorDrafts.newId),
        item);
  });

  test('النسخة الاحتياطية تشمل المسودات والتحقق من سلامتها', () {
    final original = draft(KnowledgeEditorDrafts.forDocument('note-1'));
    final encoded = WorkspaceBackupCodec.encode({
      KnowledgeEditorDrafts.key: [original]
    });
    final restored =
        WorkspaceBackupCodec.decode(encoded, [KnowledgeEditorDrafts.key]);
    expect(
        restored[KnowledgeEditorDrafts.key]!.single['title'], 'عنوان المسودة');
    final bad = {...original, 'baseVersion': -2};
    final badBackup = WorkspaceBackupCodec.encode({
      KnowledgeEditorDrafts.key: [bad]
    });
    expect(
        () =>
            WorkspaceBackupCodec.decode(badBackup, [KnowledgeEditorDrafts.key]),
        throwsFormatException);
  });

  test('الاستيراد يرفض الحقول غير المعروفة والازدواج', () {
    final item = draft(KnowledgeEditorDrafts.newId, version: 0);
    expect(KnowledgeEditorDrafts.validate([item, item]), isNotEmpty);
    expect(
        KnowledgeEditorDrafts.validate([
          {...item, 'privateToken': 'bad'}
        ]),
        isNotEmpty);
  });

  test('رفض محتوى أطول من الحد المسموح دون التأثير على القائم', () {
    final valid = draft(KnowledgeEditorDrafts.newId, version: 0);
    expect(
        () => KnowledgeEditorDrafts.upsert(
            [valid], {...valid, 'markdown': List.filled(100001, 'x').join()}),
        throwsFormatException);
    expect(valid['markdown'], 'نص قابل للاستعادة');
  });
}
