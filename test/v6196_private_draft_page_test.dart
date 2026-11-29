import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_private_draft_page.dart';

void main() {
  final row = {
    'id': 'abc',
    'version': 1,
    'baseRevision': 2,
    'updatedAtMs': 100
  };
  test('directory accepts only bounded metadata and consistent cursor', () {
    final p = KnowledgePrivateDraftPage.parse({
      'items': [row],
      'nextCursor': 'abc'
    });
    expect(p.items.single.id, 'abc');
    expect(p.nextCursor, 'abc');
  });
  test('duplicate and mismatched cursor are rejected', () {
    expect(
        () => KnowledgePrivateDraftPage.parse({
              'items': [row, row],
              'nextCursor': null
            }),
        throwsFormatException);
    expect(
        () => KnowledgePrivateDraftPage.parse({
              'items': [row],
              'nextCursor': 'wrong'
            }),
        throwsFormatException);
  });
}
