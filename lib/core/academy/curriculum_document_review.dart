import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Conservative document-to-candidate extraction. A candidate is not a
/// curriculum record until the human editor reviews, edits and explicitly
/// accepts it. This code NEVER makes publication decisions.
class CurriculumDocumentCandidate {
  CurriculumDocumentCandidate(
      {required this.title,
      required this.body,
      required this.kind,
      required this.sourceLine,
      this.outcome = ''});
  String title, body, outcome;
  final String
      kind; // unit or lesson only; more structured types need full forms.
  final int sourceLine;
  bool selected = true;
}

class CurriculumDocumentReview {
  const CurriculumDocumentReview(
      {required this.name,
      required this.sha256Hex,
      required this.candidates,
      required this.warnings,
      required this.preview,
      required this.requiresHumanReview});
  final String name, sha256Hex, preview;
  final List<CurriculumDocumentCandidate> candidates;
  final List<String> warnings;
  final bool requiresHumanReview;
}

class CurriculumDocumentExtractor {
  static const maxFile = 8 * 1024 * 1024,
      maxUnpacked = 16 * 1024 * 1024,
      maxText = 450000;
  static String _unescape(String text) => text
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&amp;', '&')
          .replaceAll('&quot;', '"')
          .replaceAll('&apos;', "'")
          .replaceAllMapped(RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'), (m) {
        final x = m.group(1)!;
        final value = x.startsWith('x')
            ? int.parse(x.substring(1), radix: 16)
            : int.parse(x);
        return value > 0 && value <= 0x10FFFF ? String.fromCharCode(value) : '';
      });

  /// Inspect ZIP central-directory sizes BEFORE inflating any content.
  /// Reject zip64, encryption, truncation and excessive expansion.
  static void _guardZip(Uint8List bytes) {
    if (bytes.length < 22 || bytes.length > maxFile) {
      throw const FormatException('ملف ZIP غير صالح');
    }
    final b = ByteData.sublistView(bytes);
    int? eocd;
    for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 65557; i--) {
      if (b.getUint32(i, Endian.little) == 0x06054b50) {
        eocd = i;
        break;
      }
    }
    if (eocd == null) throw const FormatException('ترويسة DOCX مفقودة');
    final count = b.getUint16(eocd + 10, Endian.little),
        tableBytes = b.getUint32(eocd + 12, Endian.little),
        offset = b.getUint32(eocd + 16, Endian.little);
    if (count > 250 ||
        count == 0 ||
        offset + tableBytes > bytes.length ||
        count == 0xffff ||
        offset == 0xffffffff ||
        tableBytes == 0xffffffff) {
      throw const FormatException('أرشيف Word يتجاوز حدود الأمان');
    }
    var p = offset, total = 0;
    for (var n = 0; n < count; n++) {
      if (p + 46 > bytes.length ||
          b.getUint32(p, Endian.little) != 0x02014b50) {
        throw const FormatException('جدول محتويات Word غير صالح');
      }
      final flags = b.getUint16(p + 8, Endian.little),
          packed = b.getUint32(p + 20, Endian.little),
          plain = b.getUint32(p + 24, Endian.little),
          name = b.getUint16(p + 28, Endian.little),
          extra = b.getUint16(p + 30, Endian.little),
          comment = b.getUint16(p + 32, Endian.little);
      if ((flags & 1) != 0 ||
          packed == 0xffffffff ||
          plain == 0xffffffff ||
          packed == 0 && plain > 0 ||
          packed > 0 && plain > packed * 150) {
        throw const FormatException('مكون Word مضغوط أو مشفر بصورة غير آمنة');
      }
      total += plain;
      if (total > maxUnpacked ||
          p + 46 + name + extra + comment > bytes.length) {
        throw const FormatException('حجم DOCX بعد فك الضغط غير آمن');
      }
      p += 46 + name + extra + comment;
    }
    if (p != offset + tableBytes) {
      throw const FormatException('انتهاء جدول ZIP غير متوقع');
    }
  }

  static String docxText(Uint8List bytes) {
    _guardZip(bytes);
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    if (archive.length > 250) {
      throw const FormatException('عدد مكونات DOCX غير آمن');
    }
    var total = 0;
    ArchiveFile? document;
    for (final f in archive) {
      if (f.name.contains('..') ||
          f.name.startsWith('/') ||
          f.name.contains('\\')) {
        throw const FormatException('مسار غير آمن في DOCX');
      }
      total += f.size;
      if (total > maxUnpacked) {
        throw const FormatException('بيانات Word المضغوطة تتجاوز الحدود');
      }
      final name = f.name.toLowerCase();
      if (name.endsWith('vbaproject.bin') ||
          name.endsWith('.exe') ||
          name.startsWith('word/embeddings/') ||
          name.contains('activex/')) {
        throw const FormatException('مرفق نشط أو كائن تنفيذي داخل Word');
      }
      if (f.name == 'word/document.xml') document = f;
      if (name.endsWith('.rels') && f.size < 200000) {
        final content = f.content;
        if (content is List<int> &&
            RegExp(r'TargetMode\s*=', caseSensitive: false)
                .hasMatch(utf8.decode(content, allowMalformed: true)) &&
            utf8
                .decode(content, allowMalformed: true)
                .toLowerCase()
                .contains('external')) {
          throw const FormatException('العلاقات الخارجية في Word غير مسموحة');
        }
      }
    }
    if (document == null || document.size > maxText * 6) {
      throw const FormatException('المستند غير صالح');
    }
    final content = document.content;
    if (content is! List<int>) {
      throw const FormatException('تعذر قراءة مستند Word');
    }
    final xml = utf8.decode(content, allowMalformed: false);
    final paragraphs = <String>[];
    for (final p
        in RegExp(r'<w:p(?:\s[^>]*)?>[\s\S]*?<\/w:p>', caseSensitive: false)
            .allMatches(xml)) {
      final raw = p
          .group(0)!
          .replaceAll(RegExp(r'<w:tab\b[^>]*/>'), '\t')
          .replaceAll(RegExp(r'<w:br\b[^>]*/>'), '\n');
      final text = _unescape(raw.replaceAll(RegExp(r'<[^>]+>'), ''));
      if (text.trim().isNotEmpty) paragraphs.add(text.trim());
    }
    return paragraphs.join('\n');
  }

  static CurriculumDocumentReview fromText(
      String source, String name, String sha,
      {bool manualImage = false}) {
    if (source.length > maxText) {
      throw const FormatException('نص المستند يتجاوز الحد المسموح');
    }
    final lines = source
        .split(RegExp(r'\r?\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final unit = RegExp(
        r'^(?:الوحدة|Unit)\s*([0-9٠-٩]+)?\s*[:.\-–]?\s*(.{3,150})$',
        caseSensitive: false);
    final lesson = RegExp(
        r'^(?:الدرس|Lesson|المحاضرة)\s*([0-9٠-٩]+)?\s*[:.\-–]?\s*(.{3,150})$',
        caseSensitive: false);
    final items = <CurriculumDocumentCandidate>[];
    String? kind, title;
    var start = 0;
    void flush(int end) {
      if (kind == null || title == null) return;
      final chunks = lines.skip(start).take(end - start).toList();
      final outcomeLine = chunks
          .where((line) => RegExp(
                  r'^(?:مخرجات التعلم|نواتج التعلم|الهدف التعليمي|Learning Outcomes?)\s*[:：]',
                  caseSensitive: false)
              .hasMatch(line))
          .take(1)
          .toList();
      final outcome = outcomeLine.isEmpty
          ? ''
          : outcomeLine.first
              .replaceFirst(RegExp(r'^[^:：]*[:：]\s*'), '')
              .trim();
      final content = chunks.join('\n');
      items.add(CurriculumDocumentCandidate(
          title: title,
          body: content,
          kind: kind,
          sourceLine: start + 1,
          outcome: outcome));
    }

    for (var i = 0; i < lines.length; i++) {
      final a = unit.firstMatch(lines[i]), b = lesson.firstMatch(lines[i]);
      if (a == null && b == null) continue;
      flush(i);
      kind = a != null ? 'unit' : 'lesson';
      title = (a ?? b)!.group(2)!.trim();
      start = i + 1;
    }
    flush(lines.length);
    if (items.isEmpty && source.trim().isNotEmpty) {
      // Avoid fabricating academic headings; ask the teacher to review a
      // single lesson candidate and supply its true name.
      items.add(CurriculumDocumentCandidate(
          title: 'درس مستخرج — يلزم تحديد العنوان',
          body: source.trim(),
          kind: 'lesson',
          sourceLine: 1));
    }
    return CurriculumDocumentReview(
        name: name,
        sha256Hex: sha,
        candidates: items,
        preview:
            source.substring(0, source.length > 2500 ? 2500 : source.length),
        requiresHumanReview: true,
        warnings: [
          'المحتوى المرشح ليس درسًا أو وحدة معتمدة حتى تتم مراجعته وتحريره ونشره وفق صلاحيات الأكاديمية',
          if (manualImage)
            'تم إدخال النص يدويًا؛ لا توجد خدمة OCR أو تحقق من الصورة في هذا الإصدار',
          if (items.length > 80)
            'المستند يحتوي مرشحات كثيرة؛ قسمه إلى دفعات مراجعة',
        ]);
  }

  static Future<CurriculumDocumentReview> extract(Uint8List bytes, String name,
      {String? imageTranscript}) async {
    if (bytes.isEmpty || bytes.length > maxFile) {
      throw const FormatException('حجم الملف غير صالح');
    }
    final sha = sha256.convert(bytes).toString();
    final lower = name.toLowerCase();
    String text;
    if (lower.endsWith('.docx')) {
      text = docxText(bytes);
    } else if (lower.endsWith('.pdf')) {
      if (bytes.length < 5 ||
          ascii.decode(bytes.sublist(0, 5), allowInvalid: true) != '%PDF-') {
        throw const FormatException('توقيع PDF غير صالح');
      }
      final doc = PdfDocument(inputBytes: bytes);
      try {
        if (doc.pages.count > 100) {
          throw const FormatException('ملف PDF أكبر من 100 صفحة');
        }
        text = PdfTextExtractor(doc).extractText();
      } finally {
        doc.dispose();
      }
      if (text.trim().isEmpty) {
        throw const FormatException(
            'الملف الممسوح ضوئيًا لا يحتوي طبقة نصية؛ يلزم OCR موثوق أو تفريغ بشري');
      }
    } else if (RegExp(r'\.(png|jpg|jpeg|webp)$').hasMatch(lower)) {
      final png = bytes.length > 8 &&
          bytes[0] == 137 &&
          bytes[1] == 80 &&
          bytes[2] == 78 &&
          bytes[3] == 71;
      final jpg = bytes.length > 3 &&
          bytes[0] == 255 &&
          bytes[1] == 216 &&
          bytes[2] == 255;
      final webp = bytes.length > 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
      if (!png && !jpg && !webp) {
        throw const FormatException('توقيع ملف الصورة غير صالح');
      }
      if (imageTranscript == null || imageTranscript.trim().length < 8) {
        throw const FormatException('الصورة تحتاج تفريغًا يدويًا قبل المعاينة');
      }
      text = imageTranscript.trim();
    } else {
      throw const FormatException(
          'الصيغ المدعومة: PDF وDOCX والصور مع تفريغ يدوي');
    }
    return fromText(text, name, sha, manualImage: imageTranscript != null);
  }

  static List<Map<String, dynamic>> reviewedRecords(
      CurriculumDocumentReview review, String courseId,
      {required bool confirmed}) {
    if (!confirmed || !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(courseId)) {
      throw const FormatException(
          'لا يتم إنشاء مسودات دون مراجعة بشرية وتحديد الدورة');
    }
    final result = <Map<String, dynamic>>[];
    if (review.candidates.where((c) => c.selected).length > 80) {
      throw const FormatException('اختر 80 عنصرًا أو أقل للمراجعة الواحدة');
    }
    for (var i = 0; i < review.candidates.length; i++) {
      final c = review.candidates[i];
      if (!c.selected) continue;
      if (c.title.trim().length < 3 ||
          c.title.length > 160 ||
          c.outcome.length > 400 ||
          c.body.length > 60000 ||
          c.body.contains('\u0000')) {
        throw FormatException('المرشح ${i + 1} يحتاج تصحيح عنوانه أو نصه');
      }
      final hash = sha256
          .convert(utf8.encode('${review.sha256Hex}|$i|$courseId|${c.kind}'));
      final id = 'doc_${hash.toString().substring(0, 28)}';
      if (c.kind == 'unit') {
        result.add({
          'type': 'unit',
          'recordId': id,
          'courseId': courseId,
          'title': c.title.trim(),
          'outcome': c.outcome.trim(),
          'durationSeconds': 0
        });
      } else {
        final blocks = <Map<String, dynamic>>[];
        for (var j = 0; j < c.body.length; j += 3000) {
          blocks.add({
            'kind': 'text',
            'title': 'جزء من الوثيقة ${blocks.length + 1}',
            'body': c.body.substring(
                j, j + 3000 > c.body.length ? c.body.length : j + 3000)
          });
        }
        if (blocks.length > 20) {
          throw const FormatException('الدرس يحتاج تقسيمًا إلى أجزاء أصغر');
        }
        result.add({
          'type': 'lesson',
          'recordId': id,
          'parentId': courseId,
          'title': c.title.trim(),
          'description': c.outcome.isEmpty
              ? 'استخراج من ${review.name} — مراجعة بشرية مطلوبة'
              : 'مخرجات مرشحة: ${c.outcome} — مصدر: ${review.name}',
          'unitId': '',
          'sequence': i < 100 ? i + 1 : 100,
          'durationSeconds': 0,
          'contentBlocks': blocks,
          'prerequisites': <String>[]
        });
      }
    }
    if (result.isEmpty) throw const FormatException('لم يتم اختيار أي عناصر');
    return result;
  }
}
