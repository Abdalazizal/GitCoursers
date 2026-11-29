import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_batch.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_transfer.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_history.dart';

void main() {
  final table = DocumentTable.checked([
    ['name', 'score'],
    ['B', '2'],
    ['A', '10'],
    ['C', '2'],
    ['D', '']
  ], [
    'default',
    'right'
  ]);
  test('numeric sorting is stable, preserves header and keeps blanks last', () {
    final result =
        DocumentTableBatch.sort(table, 1, numeric: true, descending: true);
    expect(result.rows.map((r) => r.first), ['name', 'A', 'B', 'C', 'D']);
    expect(result.alignment, table.alignment);
    expect(table.rows[1].first, 'B');
  });
  test('numeric sorting rejects nonfinite or nonnumeric cells', () {
    expect(
        () =>
            DocumentTableBatch.sort(table.cell(1, 1, 'NaN'), 1, numeric: true),
        throwsFormatException);
    expect(
        () => DocumentTableBatch.sort(table.cell(1, 1, 'x'), 1, numeric: true),
        throwsFormatException);
  });
  test('batch fill preserves other rows and header', () {
    final next = DocumentTableBatch.fill(table, 1, {1, 3}, '7');
    expect(next.rows.map((r) => r[1]), ['score', '7', '10', '7', '']);
    expect(table.rows[1][1], '2');
  });
  test('duplicate and remove preserve row order', () {
    expect(DocumentTableBatch.duplicate(table, {1, 3}).rows.map((r) => r.first),
        ['name', 'B', 'B', 'A', 'C', 'C', 'D']);
    expect(DocumentTableBatch.remove(table, {1, 3}).rows.map((r) => r.first),
        ['name', 'A', 'D']);
  });
  test('cannot alter header via selection or exceed max rows', () {
    expect(() => DocumentTableBatch.remove(table, {0}), throwsFormatException);
    expect(() => DocumentTableBatch.duplicate(DocumentTable.blank(2, 100), {1}),
        throwsFormatException);
  });
  test('search limits results to selected column', () {
    expect(DocumentTableBatch.matching(table, '2', column: 1), {1, 3});
    expect(DocumentTableBatch.matching(table, 'a', column: 0), {2});
  });
  test('TSV rectangular parsing accepts CRLF and trailing empty cells', () {
    final t = DocumentTableTransfer.parse('a\tb\r\n1\t\r\n');
    expect(t.rows, [
      ['a', 'b'],
      ['1', '']
    ]);
  });
  test('TSV rejects uneven, oversized, or unsupported cells', () {
    expect(() => DocumentTableTransfer.parse('a\tb\n1'), throwsFormatException);
    expect(() => DocumentTableTransfer.parse('a\nb|c'), throwsFormatException);
    expect(() => DocumentTableTransfer.parse('a\n${'x' * 501}'),
        throwsFormatException);
  });
  test('clipboard export neutralizes formula prefixes', () {
    final t = DocumentTable.checked([
      ['a', 'b'],
      ['=1+2', ' @x']
    ], [
      'default',
      'default'
    ]);
    expect(DocumentTableTransfer.spreadsheetText(t), "a\tb\n'=1+2\t' @x");
  });
  test('batch edit is one undo step', () {
    final history = DocumentTableHistory(table);
    history.apply(DocumentTableBatch.fill(table, 1, {1, 2}, '5'));
    history.undo();
    expect(history.current.markdown(), table.markdown());
    history.redo();
    expect(history.current.rows[1][1], '5');
  });
}
