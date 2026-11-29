import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_page.dart';

void main() {
  test('empty page can still carry a continuation cursor', () {
    final page = KnowledgeSharePage.parse({'items': [], 'nextCursor': 'next'});
    expect(page.items, isEmpty);
    expect(page.nextCursor, 'next');
  });
  test('duplicate share IDs and oversized pages are rejected', () {
    expect(
        () => KnowledgeSharePage.parse({
              'items': [
                {'id': 'same'},
                {'id': 'same'}
              ]
            }),
        throwsFormatException);
    expect(
        () => KnowledgeSharePage.parse({
              'items': List.generate(51, (i) => {'id': '$i'})
            }),
        throwsFormatException);
  });
}
