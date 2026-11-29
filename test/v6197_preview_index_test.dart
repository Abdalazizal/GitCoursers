import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_preview_index.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_preview.dart';

void main() {
  final blocks = MarkdownPreview.parse(
      '# عنوان\n\n| اسم | نتيجة |\n| --- | --- |\n| أحمد | ناجح |\n\nنص');
  test('Arabic search matches table cells without modifying content', () {
    expect(DocumentPreviewIndex.find(blocks, 'احمد', 'all'), [1]);
    expect(DocumentPreviewIndex.find(blocks, 'احمد', 'heading'), isEmpty);
  });
  test('filter alone returns appropriate block kinds', () {
    expect(DocumentPreviewIndex.find(blocks, '', 'table'), [1]);
    expect(DocumentPreviewIndex.find(blocks, '', 'all'), [0, 1, 2]);
  });
}
