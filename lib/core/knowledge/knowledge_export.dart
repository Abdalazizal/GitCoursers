import 'dart:convert';

import 'package:archive/archive.dart';

import 'knowledge_studio.dart';

/// Export of summaries as Markdown, JSON, Word (DOCX), or PDF. Files are built on this device;
/// nothing is sent anywhere. PDF is built by KnowledgePdf, which draws real text with embedded
/// fonts. DOCX is a plain Word package written here, with right-to-left paragraphs. Neither the
/// DOCX nor the PDF has been opened on a device.
class KnowledgeExport {
  const KnowledgeExport._();

  static const formats = {
    'md': 'Markdown',
    'json': 'JSON',
    'txt': 'نص عادي',
    'docx': 'Word (DOCX)',
    'pdf': 'PDF'
  };
  static const separator = '\n\n---\n\n';
  static const maxSelected = 50;

  static String? validateSelection(List<Map<String, dynamic>> docs) {
    if (docs.isEmpty) return 'لم يُحدَّد ملخص للتصدير';
    if (docs.length > maxSelected) {
      return 'العدد الأقصى للتصدير دفعة واحدة هو $maxSelected ملخصًا';
    }
    return null;
  }

  static String bundleMarkdown(List<Map<String, dynamic>> docs) =>
      docs.map(KnowledgeStudio.exportDocument).join(separator);

  static String bundleText(List<Map<String, dynamic>> docs) =>
      paragraphs(docs).map((p) => p.text).join('\n');

  /// Same format as the studio's full export, limited to the selected documents.
  static String bundleJson(List<Map<String, dynamic>> docs) =>
      KnowledgeStudio.exportJson(docs);

  /// Paragraphs for the DOCX body. A title and every line that starts with `#` are headings.
  static List<({String text, bool heading})> paragraphs(
      List<Map<String, dynamic>> docs) {
    final out = <({String text, bool heading})>[];
    for (var i = 0; i < docs.length; i++) {
      if (i > 0) out.add((text: '', heading: false));
      final doc = docs[i];
      out.add((text: '${doc['title']}', heading: true));
      for (final line in '${doc['markdown']}'.split('\n')) {
        final heading = line.startsWith('#');
        out.add((
          text: heading ? line.replaceFirst(RegExp(r'^#+\s*'), '') : line,
          heading: heading
        ));
      }
      final source = '${doc['sourceRef']}'.trim();
      if (source.isNotEmpty) {
        out.add((
          text: 'المصدر (أضافه المستخدم؛ غير محقق آليًا): $source',
          heading: false
        ));
      }
      out.add((
        text:
            'المجلد: ${doc['folder']} | الوسوم: ${(doc['tags'] as List).join('، ')}',
        heading: false
      ));
    }
    return out;
  }

  static String _xmlText(String s) => s
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  /// The body part of a Word document. Each paragraph is right-to-left and right-aligned.
  static String documentXml(List<({String text, bool heading})> paragraphs) {
    final body = StringBuffer();
    for (final p in paragraphs) {
      final bold = p.heading ? '<w:b/>' : '';
      body.write('<w:p><w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr>'
          '<w:r><w:rPr>$bold<w:rtl/></w:rPr>'
          '<w:t xml:space="preserve">${_xmlText(p.text)}</w:t></w:r></w:p>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body>$body<w:sectPr/></w:body></w:document>';
  }

  static const _contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';

  static const _rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
      'Target="word/document.xml"/>'
      '</Relationships>';

  /// The DOCX file bytes: a zip with the content types, the package relations, and the body.
  static List<int> docx(List<Map<String, dynamic>> docs) {
    final parts = <String, String>{
      '[Content_Types].xml': _contentTypes,
      '_rels/.rels': _rels,
      'word/document.xml': documentXml(paragraphs(docs)),
    };
    final archive = Archive();
    for (final e in parts.entries) {
      final bytes = utf8.encode(e.value);
      archive.addFile(ArchiveFile(e.key, bytes.length, bytes));
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('تعذر إنشاء ملف Word');
    return encoded;
  }
}
