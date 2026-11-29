import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_export.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> doc(String id, String title, String md,
        {String source = ''}) =>
    KnowledgeStudio.create(
        id: id,
        title: title,
        markdown: md,
        folder: 'عام/رياضيات',
        tags: const ['جبر'],
        sourceRef: source,
        now: DateTime.utc(2026, 1, 1));

void main() {
  test('an empty selection and a selection over the limit are rejected', () {
    expect(KnowledgeExport.validateSelection([]), isNotNull);
    expect(KnowledgeExport.validateSelection([doc('a', 'أ', 'نص')]), isNull);
    expect(
        KnowledgeExport.validateSelection(List.generate(
            KnowledgeExport.maxSelected + 1, (i) => doc('d$i', 'أ', 'نص'))),
        isNotNull);
  });

  test('bundled Markdown keeps the order and separates the summaries', () {
    final out = KnowledgeExport.bundleMarkdown(
        [doc('a', 'أ', 'نص'), doc('b', 'ب', 'نص ثان')]);
    expect(out, contains('# أ'));
    expect(out, contains('# ب'));
    expect(out, contains(KnowledgeExport.separator));
    expect(out.indexOf('# أ') < out.indexOf('# ب'), isTrue);
  });

  test(
      'bundled JSON uses the documented format and holds only the selected documents',
      () {
    final map = jsonDecode(KnowledgeExport.bundleJson(
        [doc('a', 'أ', 'نص'), doc('b', 'ب', 'نص')])) as Map<String, dynamic>;
    expect(map['format'], 'smart_horizons_knowledge_v1');
    expect((map['documents'] as List).length, 2);
  });

  test(
      'a title and lines starting with # are headings, and the source is kept as stated',
      () {
    final p = KnowledgeExport.paragraphs(
        [doc('a', 'ملخص', '# قسم\nنص', source: 'كتاب')]);
    expect(p.first, (text: 'ملخص', heading: true));
    expect(p[1], (text: 'قسم', heading: true));
    expect(p[2], (text: 'نص', heading: false));
    expect(p.any((x) => x.text.contains('غير محقق آليًا): كتاب')), isTrue);
  });

  test('the Word body escapes markup and marks paragraphs right-to-left', () {
    final xml = KnowledgeExport.documentXml([(text: 'أ & <ب>', heading: true)]);
    expect(xml, contains('<w:t xml:space="preserve">أ &amp; &lt;ب&gt;</w:t>'));
    expect(xml, contains('<w:bidi/>'));
    expect(xml, contains('<w:rtl/>'));
    expect(xml, contains('<w:b/><w:rtl/>'));
  });

  test('control characters are removed so the Word body stays valid XML', () {
    final xml =
        KnowledgeExport.documentXml([(text: 'a\u0001b', heading: false)]);
    expect(xml, contains('<w:t xml:space="preserve">ab</w:t>'));
  });

  test(
      'the Word package holds the required parts and the Arabic text survives unzipping',
      () {
    final archive = ZipDecoder()
        .decodeBytes(KnowledgeExport.docx([doc('a', 'ملخص', 'نص عربي')]));
    final names = archive.files.map((f) => f.name).toList();
    expect(
        names,
        containsAll(
            ['[Content_Types].xml', '_rels/.rels', 'word/document.xml']));
    final body = archive.files.firstWhere((f) => f.name == 'word/document.xml');
    expect(utf8.decode(body.content as List<int>), contains('نص عربي'));
  });
}
