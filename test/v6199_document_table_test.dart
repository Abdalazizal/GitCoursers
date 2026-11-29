import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_history.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_index.dart';

void main() {
  const source =
      'مقدمة\r\n\r\n| اسم | درجة |\r\n| --- | ---: |\r\n| علي | 9 |\r\n\r\nخاتمة';
  test('table change preserves surrounding CRLF text', () {
    final t = DocumentTableIndex.scan(source).single;
    expect(t.table.alignment, ['default', 'right']);
    expect(t.replace(source, t.table.cell(1, 1, '10'), limit: 1000),
        source.replaceFirst('| علي | 9 |', '| علي | 10 |'));
  });
  test('moves columns together with alignment and data', () {
    final t = DocumentTableIndex.scan(source).single.table.moveColumn(1, 0);
    expect(t.rows, [
      ['درجة', 'اسم'],
      ['9', 'علي']
    ]);
    expect(t.alignment, ['right', 'default']);
  });
  test('rejects deleting the header and last column', () {
    final t = DocumentTable.blank(1, 1);
    expect(() => t.removeRow(0), throwsFormatException);
    expect(() => t.removeColumn(0), throwsFormatException);
  });
  test('undo and redo retain immutable tables', () {
    final t = DocumentTable.blank(2, 2), h = DocumentTableHistory(t);
    h.apply(t.cell(1, 0, 'قيمة'));
    expect(h.current.rows[1][0], 'قيمة');
    h.undo();
    expect(h.current.rows[1][0], '');
    h.redo();
    expect(h.current.rows[1][0], 'قيمة');
    expect(t.rows[1][0], '');
  });
  test('code tables and malformed or escaped tables are not changed', () {
    expect(
        DocumentTableIndex.scan(
            '```\n| a |\n| --- |\n```\n\n|\n| --- |\n\n| a | b |\n| --- | --- |\n| \\| b |'),
        isEmpty);
  });
  test('rejects over-limit source and embedded pipe cells', () {
    expect(() => DocumentTable.blank(2, 1).cell(1, 0, 'a|b'),
        throwsFormatException);
    expect(
        () => DocumentTableIndex.append('text', DocumentTable.blank(2, 1),
            limit: 4),
        throwsFormatException);
  });
  test('unclosed fenced code blocks table changes', () {
    expect(() => DocumentTableIndex.scan('```\ntext'), throwsFormatException);
  });
}
