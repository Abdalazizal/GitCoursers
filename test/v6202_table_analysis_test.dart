import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_analysis.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_table_history.dart';

void main() {
  final t = DocumentTable.checked([
    ['student', 'score'],
    ['A', '2'],
    ['A', '10'],
    ['B', '2'],
    ['B', ''],
    ['C', 'text']
  ], [
    'default',
    'right'
  ]);
  test('statistics distinguish numeric values, empty and invalid', () {
    final r = DocumentColumnAnalysis.inspect(t, 1);
    expect(
        [r.count, r.numeric, r.blank, r.invalid, r.distinct], [5, 3, 1, 1, 3]);
    expect(r.sum, 14);
    expect(r.average, closeTo(14 / 3, .00001));
    expect(r.min, 2);
    expect(r.max, 10);
  });
  test('deduplicate selected keys retains first rows and header', () {
    final next = DocumentColumnAnalysis.deduplicate(t, {0});
    expect(next.rows, [
      ['student', 'score'],
      ['A', '2'],
      ['B', '2'],
      ['C', 'text']
    ]);
    expect(t.bodyRows, 5);
    expect(next.alignment, t.alignment);
  });
  test('transpose explicit header convention and bounds', () {
    final r = DocumentColumnAnalysis.transpose(t);
    expect(r.rows.first, ['student', 'A', 'A', 'B', 'B', 'C']);
    expect(r.bodyRows, 1);
    expect(() => DocumentColumnAnalysis.transpose(DocumentTable.blank(2, 12)),
        throwsFormatException);
  });
  test('replace only selected body cells and preserve header', () {
    final r = DocumentColumnAnalysis.replace(t, 1, {1, 2}, '2', '20');
    expect(r.rows[1][1], '20');
    expect(r.rows[3][1], '2');
    expect(r.rows.first, t.rows.first);
    expect(() => DocumentColumnAnalysis.replace(t, 1, {0}, 'score', 'new'),
        throwsFormatException);
  });
  test('analysis edits remain undoable as one action', () {
    final h = DocumentTableHistory(t);
    h.apply(DocumentColumnAnalysis.deduplicate(t, {0}));
    h.undo();
    expect(h.current.markdown(), t.markdown());
  });
  test('overflow not presented as numeric sum', () {
    final r = DocumentColumnAnalysis.inspect(
        DocumentTable.checked([
          ['value'],
          ['1e308'],
          ['1e308']
        ], [
          'default'
        ]),
        0);
    expect(r.numeric, 2);
    expect(r.sum, isNull);
    expect(r.average, isNull);
  });
}
