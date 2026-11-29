import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_csv_import.dart';
import 'package:smart_horizons_academy/core/academy/academy_graph_layout.dart';

Map<String, dynamic> n(String id, String title) => {'id': id, 'title': title};
Map<String, dynamic> l(String id, String before, String after) =>
    {'id': id, 'beforeId': before, 'afterId': after};

void main() {
  test('a chain is placed one layer per step', () {
    final placed = AcademyGraphLayout.place(
      [n('A', 'أ'), n('B', 'ب'), n('C', 'ج')],
      [l('k1', 'A', 'B'), l('k2', 'B', 'C')],
    );
    expect(placed['A'], (layer: 0, row: 0));
    expect(placed['B'], (layer: 1, row: 0));
    expect(placed['C'], (layer: 2, row: 0));
  });

  test('a diamond puts the join after the longest prerequisite path', () {
    final placed = AcademyGraphLayout.place(
      [n('A', 'أ'), n('B', 'ب'), n('C', 'ت'), n('D', 'ث')],
      [
        l('k1', 'A', 'B'),
        l('k2', 'A', 'C'),
        l('k3', 'B', 'D'),
        l('k4', 'C', 'D')
      ],
    );
    expect(placed['A'], (layer: 0, row: 0));
    expect(placed['B'], (layer: 1, row: 0));
    expect(placed['C'], (layer: 1, row: 1));
    expect(placed['D'], (layer: 2, row: 0));
  });

  test('unlinked nodes, self links and links to unknown nodes are left out',
      () {
    final placed = AcademyGraphLayout.place(
      [n('A', 'أ'), n('B', 'ب'), n('X', 'منفرد')],
      [l('k1', 'A', 'B'), l('k2', 'A', 'A'), l('k3', 'A', 'missing')],
    );
    expect(placed.keys.toSet(), {'A', 'B'});
    expect(placed['B'], (layer: 1, row: 0));
  });

  test('a cycle does not hang the layout', () {
    final placed = AcademyGraphLayout.place(
      [n('A', 'أ'), n('B', 'ب')],
      [l('k1', 'A', 'B'), l('k2', 'B', 'A')],
    );
    expect(placed.keys.toSet(), {'A', 'B'});
  });

  test('headers and sample rows come from the file', () {
    const text = 'id,type,title\nF1,field,أ\nL1,lesson,ب\nS1,skill,ج\n';
    expect(AcademyCsvImport.headers(text), ['id', 'type', 'title']);
    expect(AcademyCsvImport.sample(text).length, 3);
    expect(AcademyCsvImport.sample(text, rows: 1), [
      ['F1', 'field', 'أ']
    ]);
  });

  test('the default mapping keeps only headers that are field names', () {
    expect(
        AcademyCsvImport.defaultMapping(
            ['id', 'type', 'title', 'status', 'unknown']),
        {'id': 'id', 'type': 'type', 'title': 'title'});
  });

  test('mapping issues name a missing required field and a field mapped twice',
      () {
    expect(AcademyCsvImport.mappingIssues({'id': 'id', 'type': 'type'}),
        ['الحقل المطلوب غير مربوط: title']);
    expect(
        AcademyCsvImport.mappingIssues(
            {'a': 'id', 'b': 'id', 'c': 'type', 'd': 'title'}),
        ['الحقل id مربوط أكثر من مرة']);
    expect(
        AcademyCsvImport.mappingIssues({'a': 'id', 'c': 'type', 'd': 'title'}),
        isEmpty);
  });

  test(
      'a supplied mapping that leaves out title is refused, not silently filled',
      () {
    expect(
      () => AcademyCsvImport.toNodes('id,type,title\nF1,field,أ\n',
          mapping: const {'id': 'id', 'type': 'type'}),
      throwsA(isA<FormatException>()
          .having((e) => e.message, 'message', contains('title'))),
    );
  });
}
