import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_csv_import.dart';

void main() {
  test('row limit: 2000 data rows are accepted, 2001 are refused', () {
    List<List<String>> rows(int count) => [
          ['id', 'type', 'title'],
          for (var i = 0; i < count; i++) ['n$i', 'lesson', 'درس $i'],
        ];
    expect(
        AcademyCsvImport.fromRows(rows(AcademyCsvImport.maxRows)).nodes.length,
        2000);
    expect(() => AcademyCsvImport.fromRows(rows(AcademyCsvImport.maxRows + 1)),
        throwsFormatException);
  });

  test('an empty file is refused, both as text and as rows', () {
    expect(() => AcademyCsvImport.toNodes(''), throwsFormatException);
    expect(() => AcademyCsvImport.fromRows([]), throwsFormatException);
  });

  test('an unclosed quote is refused as a CSV error', () {
    expect(() => AcademyCsvImport.parseCsv('id,title\n"abc'),
        throwsFormatException);
  });

  test(
      'a column mapped to an unknown field is reported as unused, not imported',
      () {
    final result = AcademyCsvImport.fromRows([
      ['code', 'kind', 'name', 'extra'],
      ['a', 'lesson', 'أ', 'x'],
    ], mapping: {
      'code': 'id',
      'kind': 'type',
      'name': 'title',
      'extra': 'color'
    });
    expect(result.nodes.length, 1);
    expect(result.nodes.first.containsKey('color'), isFalse);
    expect(result.warnings, ['عمود غير مستخدم: extra']);
  });

  test('headers and values are trimmed before matching', () {
    final result =
        AcademyCsvImport.toNodes(' id , type , title \n a , lesson , A ');
    expect(result.nodes.length, 1);
    expect(result.nodes.first['id'], 'a');
    expect(result.nodes.first['title'], 'A');
    expect(result.warnings, isEmpty);
  });

  test('a short row without a title is skipped and the warning names its line',
      () {
    final result = AcademyCsvImport.toNodes('id,type,title\na,lesson');
    expect(result.nodes, isEmpty);
    expect(result.warnings, ['السطر 2: عنوان فارغ، تم تخطيه']);
  });

  test(
      'a blank parent cell means no parent; a missing parent is caught by validation',
      () {
    final blank =
        AcademyCsvImport.toNodes('id,type,title,parentId\na,lesson,A,').nodes;
    expect(blank.first['parentId'], isNull);

    final orphan =
        AcademyCsvImport.toNodes('id,type,title,parentId\nl1,lesson,A,ghost')
            .nodes;
    expect(orphan.first['parentId'], 'ghost');
    final errors = AcademyCurriculum.validateNodes(orphan);
    expect(errors.any((e) => e.startsWith('ارتباط أب غير صالح: l1')), isTrue);
  });

  test(
      'durations: 1440 is kept, 1441 and 0 are skipped with their line numbers',
      () {
    final result = AcademyCsvImport.toNodes(
        'id,type,title,durationMinutes\na,lesson,A,1440\nb,lesson,B,1441\nc,lesson,C,0');
    expect(result.nodes.map((n) => n['id']).toList(), ['a']);
    expect(result.nodes.first['durationMinutes'], 1440);
    expect(result.warnings, [
      'السطر 3: مدة غير صالحة، تم تخطيه',
      'السطر 4: مدة غير صالحة، تم تخطيه',
    ]);
  });
}
