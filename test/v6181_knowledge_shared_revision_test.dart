import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_shared_revision.dart';

void main() {
  const data = {
    'title': 'عنوان',
    'markdown': 'نص',
    'revision': 2,
    'canEdit': true,
    'isOwner': false,
    'role': 'edit'
  };
  test('uses authoritative revision as next save base', () {
    final row = KnowledgeSharedRevision.parse(data);
    expect(row.editPayload('id', 'عنوان', 'نص جديد'), {
      'id': 'id',
      'expectedRevision': 2,
      'title': 'عنوان',
      'markdown': 'نص جديد'
    });
  });
  test('detects dirty content', () {
    final row = KnowledgeSharedRevision.parse(data);
    expect(row.differs('عنوان', 'نص'), false);
    expect(row.differs('عنوان', 'جديد'), true);
  });
  test('rejects invalid revision and role', () {
    expect(() => KnowledgeSharedRevision.parse({...data, 'revision': 0}),
        throwsFormatException);
    expect(() => KnowledgeSharedRevision.parse({...data, 'role': 'root'}),
        throwsFormatException);
  });
}
