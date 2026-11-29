import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_document_review.dart';

void main() {
  test('extraction keeps document origin and requires human review', () {
    const sample =
        'الوحدة 1: أساسيات الفيزياء\nمقدمة عامة\nالدرس 1: الحركة\nتعريف الحركة';
    final doc = CurriculumDocumentExtractor.fromText(
        sample, 'source.docx', List.filled(64, 'a').join());
    expect(doc.candidates.length, 2);
    expect(doc.candidates[0].kind, 'unit');
    expect(doc.candidates[1].kind, 'lesson');
    expect(
        () => CurriculumDocumentExtractor.reviewedRecords(doc, 'course_1',
            confirmed: false),
        throwsFormatException);
    final rows = CurriculumDocumentExtractor.reviewedRecords(doc, 'course_1',
        confirmed: true);
    expect(rows.length, 2);
    expect(rows[0]['type'], 'unit');
    expect(rows[1]['type'], 'lesson');
    expect(rows[1]['parentId'], 'course_1');
    expect(rows[1].containsKey('status'), isFalse);
  });
  test('arbitrary text remains one draft rather than invented academic units',
      () {
    final r = CurriculumDocumentExtractor.fromText(
        'لا يحتوي الملف على عناوين منهجية',
        'text',
        List.filled(64, 'b').join());
    expect(r.candidates.length, 1);
    expect(r.candidates.first.title, contains('يلزم'));
  });
  test('malicious DOCX embedded executable is refused', () {
    final ar = Archive();
    final xml =
        utf8.encode('<w:document><w:p><w:t>نص</w:t></w:p></w:document>');
    ar.addFile(ArchiveFile('word/document.xml', xml.length, xml));
    ar.addFile(ArchiveFile('word/vbaProject.bin', 3, [1, 2, 3]));
    final bytes = Uint8List.fromList(ZipEncoder().encode(ar)!);
    expect(() => CurriculumDocumentExtractor.docxText(bytes),
        throwsFormatException);
  });
  test('DOCX paragraphs extract text without HTML markup', () {
    final ar = Archive();
    final xml = utf8.encode(
        '<w:document><w:body><w:p><w:r><w:t>الوحدة 1: اللغة</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>درس تجريبي &amp; تعليمي</w:t></w:r></w:p></w:body></w:document>');
    ar.addFile(ArchiveFile('word/document.xml', xml.length, xml));
    final content = CurriculumDocumentExtractor.docxText(
        Uint8List.fromList(ZipEncoder().encode(ar)!));
    expect(content, contains('الوحدة 1: اللغة'));
    expect(content, contains('درس تجريبي & تعليمي'));
    expect(content, isNot(contains('<w:')));
  });
  test('image cannot be labeled OCR without manually supplied text', () async {
    await expectLater(
        CurriculumDocumentExtractor.extract(
            Uint8List.fromList([1, 2, 3]), 'image.png'),
        throwsFormatException);
  });
}
