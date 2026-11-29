import 'dart:convert';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Extracts only embedded PDF text; scanned images require a separate OCR engine.
class ImportedBookText {
  const ImportedBookText(this.text, this.warnings);
  final String text;
  final List<String> warnings;
}

class BookFileImporter {
  static const maxBytes = 15 * 1024 * 1024;
  static ImportedBookText extract(String filename, Uint8List bytes) {
    if (bytes.isEmpty) throw const FormatException('الملف فارغ');
    if (bytes.length > maxBytes) {
      throw const FormatException('حجم الملف أكبر من 15 ميجابايت');
    }
    final extension = filename.split('.').last.toLowerCase();
    if (extension == 'txt' || extension == 'md') {
      final text =
          utf8.decode(bytes, allowMalformed: false).replaceFirst('\uFEFF', '');
      if (text.trim().isEmpty) {
        throw const FormatException('لا يحتوي الملف على نص');
      }
      return ImportedBookText(text, const []);
    }
    if (extension == 'pdf') {
      final document = PdfDocument(inputBytes: bytes);
      try {
        if (document.pages.count > 500) {
          throw const FormatException('الحد الأقصى 500 صفحة لكل عملية استيراد');
        }
        final text = PdfTextExtractor(document).extractText();
        if (text.trim().isEmpty) {
          throw const FormatException(
              'لا يحتوي PDF على نص قابل للاستخراج؛ الملفات المصورة تحتاج OCR');
        }
        return ImportedBookText(text, const [
          'تحقق من ترتيب الفقرات والجداول: استخراج PDF قد يغير ترتيب القراءة.',
          'الصور والرسومات والتنسيقات الأصلية لا تُنقل إلى النص المستخرج.',
        ]);
      } finally {
        document.dispose();
      }
    }
    throw const FormatException('الصيغ المدعومة: PDF وTXT وMD');
  }
}
