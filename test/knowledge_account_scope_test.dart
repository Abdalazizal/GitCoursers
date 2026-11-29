import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/knowledge_account_scope.dart';

void main() {
  test('all nine knowledge keys are isolated from legacy and other accounts',
      () {
    for (final key in KnowledgeAccountScope.keys) {
      final a = KnowledgeAccountScope.resolve(key, 'a');
      expect(a, isNot(key));
      expect(a, isNot(KnowledgeAccountScope.resolve(key, 'b')));
      expect(a, isNot(KnowledgeAccountScope.resolve(key, null)));
      expect(a, KnowledgeAccountScope.resolve(key, 'a'));
    }
  });
  test('non-knowledge keys remain unchanged', () {
    expect(KnowledgeAccountScope.resolve('calendar', 'a'), 'calendar');
  });
  test('guest namespace cannot collide with account named guest', () {
    expect(KnowledgeAccountScope.resolve('knowledge_documents_v1', 'guest'),
        isNot(KnowledgeAccountScope.resolve('knowledge_documents_v1', null)));
  });
}
