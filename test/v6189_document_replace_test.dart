import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_search.dart';

void main() {
  test('replace only the selected Arabic match', () {
    expect(DocumentSearch.replaceAt('درس درس', 'درس', 'وحدة', 4, limit: 100),
        'درس وحدة');
  });
  test('reject stale and overlapping match positions', () {
    expect(() => DocumentSearch.replaceAt('aaaa', 'aa', 'b', 1, limit: 100),
        throwsFormatException);
  });
  test('reject oversize replacement and allow deleting one match', () {
    expect(() => DocumentSearch.replaceAt('aa', 'a', 'abcd', 0, limit: 2),
        throwsFormatException);
    expect(DocumentSearch.replaceAt('aa', 'a', '', 1, limit: 2), 'a');
  });
}
