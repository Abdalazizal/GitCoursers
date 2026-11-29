import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_document_resolution.dart';
import 'package:smart_horizons_academy/core/storage/knowledge_account_scope.dart';

void main() {
  final remote = <String, dynamic>{
    'id': 'a',
    'schemaVersion': 1,
    'title': 'درس',
    'markdown': 'سحابي',
    'folder': 'عام',
    'sourceRef': '',
    'tags': <String>[],
    'archived': false,
    'version': 1,
    'revisions': <Map<String, dynamic>>[],
    'createdAt': '2026-01-01T00:00:00Z',
    'updatedAt': '2026-01-01T00:00:00Z'
  };
  final local = {...remote, 'markdown': 'محلي'},
      id = 'conflict_${List.filled(64, 'a').join()}';
  final token = List.filled(64, 'b').join();
  Map<String, dynamic> result(List<Map<String, dynamic>> docs) => {
        'revision': 1,
        'payload': KnowledgeStudio.exportJson(docs),
        'token': token,
        'summary': {
          'count': docs.length,
          'copies': [
            {'originalId': 'a', 'copyId': id}
          ]
        }
      };
  test('keeps both exact documents and validates server result', () {
    final p = KnowledgeDocumentResolution.parse(
        result([
          remote,
          {...local, 'id': id}
        ]),
        expected: 1,
        local: [local],
        remote: [remote]);
    expect(p.copies['a'], id);
    expect(p.matchesCommit({'revision': 2, 'payload': p.payload}), true);
    expect(p.matchesCommit({'revision': 3, 'payload': p.payload}), false);
  });
  test('rejects omitted local copy or modified remote record', () {
    expect(
        () => KnowledgeDocumentResolution.parse(result([remote]),
            expected: 1, local: [local], remote: [remote]),
        throwsFormatException);
    expect(
        () => KnowledgeDocumentResolution.parse(
            result([
              local,
              {...local, 'id': id}
            ]),
            expected: 1,
            local: [local],
            remote: [remote]),
        throwsFormatException);
  });
  test('automatic document sync preference is isolated by account', () {
    const key = 'knowledge_documents_autosync_v1';
    expect(KnowledgeAccountScope.resolve(key, 'one'),
        isNot(KnowledgeAccountScope.resolve(key, 'two')));
    expect(KnowledgeAccountScope.resolve(key, null),
        isNot(KnowledgeAccountScope.resolve(key, 'one')));
  });
}
