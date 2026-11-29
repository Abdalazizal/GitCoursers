import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_document_resolution.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_conflict_index.dart';

void main() {
  test(
      'indexes all conflicts including beyond first 100 and filters without changing plan',
      () {
    final docs = <Map<String, dynamic>>[], copies = <String, String>{};
    for (var i = 0; i < 125; i++) {
      copies['a$i'] = 'b$i';
      docs.add(
          {'id': 'a$i', 'title': 'درس $i', 'markdown': 'نص', 'folder': 'عام'});
      docs.add({
        'id': 'b$i',
        'title': 'درس $i',
        'markdown': i.isEven ? 'نص جديد' : 'نص',
        'folder': 'عام'
      });
    }
    final plan = KnowledgeDocumentResolution(1, '', '', copies, docs),
        index = DocumentConflictIndex(plan);
    expect(index.items.length, 125);
    expect(
        index.filter('درس 124', contentOnly: true).single.originalId, 'a124');
    expect(index.filter('', contentOnly: true).length, 63);
    expect(plan.documents.length, 250);
  });
}
