import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_restore_preview.dart';

void main() {
  Map<String, dynamic> current() => {
        'revision': 2,
        'title': 'new',
        'markdown': 'current',
        'canEdit': true,
        'isOwner': true,
        'role': 'edit'
      };
  Map<String, dynamic> row() => {
        'current': current(),
        'proposed': {...current(), 'revision': 3, 'markdown': 'old'},
        'sourceRevision': 1,
        'approval': 'a' * 64,
        'unchanged': false
      };
  test('parse and commit payload match exact approved revisions', () {
    final p = KnowledgeRestorePreview.parse(row(), expected: 2, source: 1);
    expect(p.payload('s'), {
      'id': 's',
      'expectedRevision': 2,
      'revision': 1,
      'approval': 'a' * 64
    });
  });
  test('same content uses current revision', () {
    final p = KnowledgeRestorePreview.parse(
        {...row(), 'proposed': current(), 'unchanged': true},
        expected: 2, source: 1);
    expect(p.proposed.revision, 2);
  });
  test('rejects changed role, false unchanged and stale source', () {
    expect(
        () => KnowledgeRestorePreview.parse({
              ...row(),
              'proposed': {...current(), 'revision': 3, 'role': 'read'}
            }, expected: 2, source: 1),
        throwsFormatException);
    expect(
        () => KnowledgeRestorePreview.parse({...row(), 'unchanged': true},
            expected: 2, source: 1),
        throwsFormatException);
    expect(() => KnowledgeRestorePreview.parse(row(), expected: 2, source: 2),
        throwsFormatException);
  });
}
