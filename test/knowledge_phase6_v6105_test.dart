import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_export.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  test('plain text includes content and source', () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'عنوان', markdown: '# فصل\nمحتوى', sourceRef: 'كتاب');
    final text = KnowledgeExport.bundleText([doc]);
    expect(text, contains('عنوان\nفصل\nمحتوى'));
    expect(text, contains('كتاب'));
    expect(KnowledgeExport.formats.containsKey('txt'), isTrue);
  });
}
