import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_csv_import.dart';
import 'package:smart_horizons_academy/core/academy/academy_skills.dart';
import 'package:smart_horizons_academy/core/academy/academy_xlsx_reader.dart';

Uint8List buildXlsx(Map<String, String> files) {
  final archive = Archive();
  files.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

const sharedStrings = '<?xml version="1.0"?><sst>'
    '<si><t>id</t></si><si><t>type</t></si><si><t>title</t></si>'
    '<si><t>F1</t></si><si><t>field</t></si><si><t>شبكات &amp; أمن</t></si></sst>';

const sheet = '<?xml version="1.0"?><worksheet><sheetData>'
    '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c></row>'
    '<row r="2"><c r="A2" t="s"><v>3</v></c><c r="B2" t="s"><v>4</v></c><c r="C2" t="s"><v>5</v></c></row>'
    '<row r="3"><c r="A3" t="inlineStr"><is><t>F2</t></is></c><c r="C3"><v>45</v></c></row>'
    '</sheetData></worksheet>';

void main() {
  test(
      'the first sheet is read with shared strings, inline text, gaps and entities',
      () {
    final rows = AcademyXlsxReader.readFirstSheet(buildXlsx({
      'xl/worksheets/sheet1.xml': sheet,
      'xl/sharedStrings.xml': sharedStrings,
    }));
    expect(rows, [
      ['id', 'type', 'title'],
      ['F1', 'field', 'شبكات & أمن'],
      ['F2', '', '45'],
    ]);
  });

  test('a workbook without a first sheet is refused', () {
    expect(
        () => AcademyXlsxReader.readFirstSheet(
            buildXlsx({'xl/sharedStrings.xml': sharedStrings})),
        throwsA(isA<FormatException>()));
  });

  test('bytes that are not a zip are refused as not Excel', () {
    expect(
        () =>
            AcademyXlsxReader.readFirstSheet(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<FormatException>()));
  });

  test('rows read from Excel go through the same import rules', () {
    final rows = AcademyXlsxReader.readFirstSheet(buildXlsx({
      'xl/worksheets/sheet1.xml': sheet,
      'xl/sharedStrings.xml': sharedStrings,
    }));
    final parsed =
        AcademyCsvImport.fromRows(rows, now: DateTime.utc(2026, 11, 1));
    expect(parsed.nodes.map((n) => n['id']).toList(), ['F1']);
    expect(parsed.nodes.single['title'], 'شبكات & أمن');
    expect(parsed.warnings, ['السطر 3: نوع غير معروف ""، تم تخطيه']);
  });

  test('project references keep unique valid entries and drop the rest', () {
    expect(
        AcademySkills.cleanProjects([
          {'id': 'P1', 'title': 'مشروع أ'},
          {'id': 'P1', 'title': 'مكرر'},
          {'id': '', 'title': 'بلا معرف'},
          {'id': 'P2', 'title': ''},
          {'id': 'P3', 'title': 'ج'},
        ]),
        [
          {'id': 'P1', 'title': 'مشروع أ'},
          {'id': 'P3', 'title': 'ج'},
        ]);
  });

  test('project lines parse id and title, and a bar inside the title is kept',
      () {
    expect(
        AcademySkills.parseProjectLines('P1 | مشروع أ\nP2 | ب | جزء\n\nP3'), [
      {'id': 'P1', 'title': 'مشروع أ'},
      {'id': 'P2', 'title': 'ب | جزء'},
      {'id': 'P3', 'title': ''},
    ]);
    expect(
        AcademySkills.projectLines([
          {'id': 'P1', 'title': 'أ'}
        ]),
        'P1 | أ');
  });

  test('a skill with a duplicate project id is reported by validation', () {
    final issues = AcademySkills.fieldIssues({
      'id': 'S',
      'type': 'skill',
      'linkedProjects': [
        {'id': 'P1', 'title': 'أ'},
        {'id': 'P1', 'title': 'ب'},
      ],
    });
    expect(issues.length, 1);
  });
}
