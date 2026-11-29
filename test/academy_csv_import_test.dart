import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_csv_import.dart';

void main() {
  final now = DateTime.utc(2026, 11, 1);

  test('CSV parsing handles quotes, doubled quotes, CRLF, BOM and blank lines',
      () {
    expect(AcademyCsvImport.parseCsv('a,b\n"x, y","q ""z"""\n'), [
      ['a', 'b'],
      ['x, y', 'q "z"'],
    ]);
    expect(AcademyCsvImport.parseCsv('a\r\nb'), [
      ['a'],
      ['b']
    ]);
    expect(AcademyCsvImport.parseCsv('﻿id,type'), [
      ['id', 'type']
    ]);
    expect(AcademyCsvImport.parseCsv('a\n\n\nb'), [
      ['a'],
      ['b']
    ]);
    expect(() => AcademyCsvImport.parseCsv('"abc'), throwsFormatException);
  });

  test(
      'bad rows are skipped with a warning naming the line, and the good rows stay',
      () {
    const text = 'id,type,title,parentId,status,unknown\n'
        'F1,field,شبكات,,published,\n'
        'L1,lesson,درس,F1,,\n'
        ',lesson,بلا معرف,,,\n'
        'X1,bogus,عنوان,,,\n'
        'L1,lesson,مكرر,,,\n';
    final parsed = AcademyCsvImport.toNodes(text, now: now);
    expect(parsed.nodes.map((n) => n['id']).toList(), ['F1', 'L1']);
    expect(parsed.warnings, [
      'عمود الحالة يُتجاهل: الاستيراد يضيف المسودات فقط',
      'عمود غير مستخدم: unknown',
      'السطر 4 بلا معرف، تم تخطيه',
      'السطر 5: نوع غير معروف "bogus"، تم تخطيه',
      'السطر 6: معرّف مكرر "L1"، تم تخطيه',
    ]);
  });

  test('imported rows are always drafts, even when the file says published',
      () {
    final parsed = AcademyCsvImport.toNodes(
        'id,type,title,parentId,status\nF1,field,شبكات,,published\nL1,lesson,درس,F1,published\n',
        now: now);
    expect(parsed.nodes.every((n) => n['status'] == 'draft'), isTrue);
    expect(parsed.nodes.last['parentId'], 'F1');
    expect(parsed.nodes.first['parentId'], isNull);
  });

  test(
      'durations are checked: empty means 30, a valid number is kept, others are skipped',
      () {
    final parsed = AcademyCsvImport.toNodes(
        'id,type,title,durationMinutes\nL1,lesson,درس,abc\nL2,lesson,درس ٢,45\nL3,lesson,درس ٣,\nL4,lesson,درس ٤,2000\n',
        now: now);
    expect(parsed.nodes.map((n) => n['id']).toList(), ['L2', 'L3']);
    expect(parsed.nodes.map((n) => n['durationMinutes']).toList(), [45, 30]);
    expect(parsed.warnings, [
      'السطر 2: مدة غير صالحة، تم تخطيه',
      'السطر 5: مدة غير صالحة، تم تخطيه',
    ]);
  });

  test(
      'a file without id, type or title columns is refused with the missing names',
      () {
    expect(
        () => AcademyCsvImport.toNodes('id,title\nF1,مجال\n', now: now),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('type'))));
  });

  test('a column mapping renames headers to fields', () {
    final parsed = AcademyCsvImport.toNodes('معرف,نوع,العنوان\nF9,field,مجال\n',
        mapping: const {'معرف': 'id', 'نوع': 'type', 'العنوان': 'title'},
        now: now);
    expect(parsed.nodes.length, 1);
    expect(parsed.nodes.first['title'], 'مجال');
    expect(parsed.warnings, isEmpty);
  });

  test('field differences list only the fields that changed', () {
    final diffs = AcademyCsvImport.fieldDifferences(
        {'title': 'أ', 'status': 'draft'}, {'title': 'ب', 'status': 'draft'});
    expect(diffs, ['title: "أ" ← "ب"']);
  });

  test('conflict details name the id and its differing fields', () {
    final details = AcademyCsvImport.conflictDetails([
      {'id': 'F1', 'title': 'أ'}
    ], [
      {'id': 'F1', 'title': 'ب'}
    ], [
      'F1'
    ]);
    expect(details, ['F1: title: "أ" ← "ب"']);
  });
}
