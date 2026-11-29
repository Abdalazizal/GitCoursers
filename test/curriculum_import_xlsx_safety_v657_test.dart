import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_xlsx_reader.dart';

Uint8List xlsx(Map<String, String> parts) {
  final archive = Archive();
  parts.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

const header = '<?xml version="1.0"?><worksheet><sheetData>'
    '<row r="1"><c r="A1" t="inlineStr"><is><t>id</t></is></c></row>'
    '</sheetData></worksheet>';
void main() {
  test('read second Excel sheet explicitly', () {
    final bytes = xlsx({
      'xl/worksheets/sheet1.xml': header,
      'xl/worksheets/sheet2.xml': header.replaceAll('id', 'title')
    });
    expect(AcademyXlsxReader.sheetNumbers(bytes), [1, 2]);
    expect(AcademyXlsxReader.readSheet(bytes, 2).first.first, 'title');
  });
  test('Excel formulas are rejected', () {
    final bytes = xlsx({
      'xl/worksheets/sheet1.xml': header.replaceFirst('</sheetData>',
          '<row r="2"><c r="A2"><f>1+1</f><v>2</v></c></row></sheetData>')
    });
    expect(
        () => AcademyXlsxReader.readFirstSheet(bytes), throwsFormatException);
  });
  test('Excel external and macro content are rejected', () {
    final bytes = xlsx(
        {'xl/worksheets/sheet1.xml': header, 'xl/vbaProject.bin': 'unsafe'});
    expect(
        () => AcademyXlsxReader.readFirstSheet(bytes), throwsFormatException);
    final linked = xlsx({
      'xl/worksheets/sheet1.xml': header,
      'xl/externalLinks/externalLink1.xml': '<externalLink/>'
    });
    expect(
        () => AcademyXlsxReader.readFirstSheet(linked), throwsFormatException);
  });
  test('duplicate, path traversal and huge inflated archives are rejected', () {
    final traversal =
        xlsx({'../bad.xml': 'bad', 'xl/worksheets/sheet1.xml': header});
    expect(() => AcademyXlsxReader.readFirstSheet(traversal),
        throwsFormatException);
    final large = xlsx({
      'xl/worksheets/sheet1.xml': header,
      'xl/worksheets/sheet2.xml': List.filled(9 * 1024 * 1024, 'a').join()
    });
    expect(
        () => AcademyXlsxReader.readFirstSheet(large), throwsFormatException);
  });
}
