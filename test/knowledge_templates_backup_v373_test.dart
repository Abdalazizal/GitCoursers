import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  test('النسخ الاحتياطي والاستعادة يدعمان القوالب دون تعديل الهوية', () {
    final original = KnowledgeTemplates.create(
        id: 'template_1', title: 'مخطط تجربة', markdown: '## الهدف');
    final json = WorkspaceBackupCodec.encode({
      KnowledgeTemplates.key: [original]
    });
    final restored =
        WorkspaceBackupCodec.decode(json, [KnowledgeTemplates.key]);
    expect(restored[KnowledgeTemplates.key]!.single['id'], 'template_1');
    expect(restored[KnowledgeTemplates.key]!.single['markdown'], '## الهدف');
  });
  test('تُرفض بيانات قالب غير صالحة قبل الاستعادة', () {
    final original = KnowledgeTemplates.create(
        id: 't', title: 'تجربة', markdown: '## تجربة');
    final corrupted = {...original, 'version': -1};
    final json = WorkspaceBackupCodec.encode({
      KnowledgeTemplates.key: [corrupted]
    });
    expect(() => WorkspaceBackupCodec.decode(json, [KnowledgeTemplates.key]),
        throwsFormatException);
  });
}
