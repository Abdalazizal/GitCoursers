import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'knowledge_arabic.dart';
import 'knowledge_export.dart';

/// Text PDF of summaries. Text is drawn as text (selectable and searchable), using two fonts:
/// the Arabic font for Arabic-block characters and the Latin font for everything else. Lines
/// are wrapped on words by measured width. A single word wider than the line is cut at the
/// margin, which is a known limit. The fonts are passed in: the caller loads them from assets.
class KnowledgePdf {
  const KnowledgePdf._();

  static const _margin = 48.0;
  static const _bodySize = 11.0;
  static const _headingSize = 15.0;

  static Future<Uint8List> render(
    List<Map<String, dynamic>> docs, {
    required Uint8List arabicFont,
    required Uint8List latinFont,
  }) async {
    final document = PdfDocument();
    final fonts = <String, PdfTrueTypeFont>{
      'ar': PdfTrueTypeFont(arabicFont, _bodySize),
      'arH': PdfTrueTypeFont(arabicFont, _headingSize),
      'la': PdfTrueTypeFont(latinFont, _bodySize),
      'laH': PdfTrueTypeFont(latinFont, _headingSize),
    };
    try {
      final brush = PdfSolidBrush(PdfColor(0x19, 0x28, 0x3c));
      final pageFormat = PdfStringFormat(alignment: PdfTextAlignment.left);
      var page = document.pages.add();
      final size = page.getClientSize();
      final width = size.width - 2 * _margin;
      var y = _margin;

      double measure(List<({String text, bool arabic})> tokens, bool heading) {
        var total = 0.0;
        for (final t in tokens) {
          total += _font(fonts, t.arabic, heading).measureString(t.text).width;
        }
        return total;
      }

      for (final p in KnowledgeExport.paragraphs(docs)) {
        final lineHeight = p.heading ? _headingSize * 1.6 : _bodySize * 1.6;
        final lines = _wrap(
            p.text,
            (line) => measure(ArabicShaper.visualTokens(line), p.heading),
            width);
        for (final line in lines) {
          if (y + lineHeight > size.height - _margin) {
            page = document.pages.add();
            y = _margin;
          }
          final tokens = ArabicShaper.visualTokens(line);
          var x = size.width - _margin - measure(tokens, p.heading);
          for (final t in tokens) {
            final font = _font(fonts, t.arabic, p.heading);
            final w = font.measureString(t.text).width;
            page.graphics.drawString(t.text, font,
                brush: brush,
                bounds: ui.Rect.fromLTWH(x, y, w + 4, lineHeight),
                format: pageFormat);
            x += w;
          }
          y += lineHeight;
        }
        y += 6;
      }
      final bytes = await document.save();
      return Uint8List.fromList(bytes);
    } finally {
      // PdfTrueTypeFont is owned by the document and does not expose dispose().
      document.dispose();
    }
  }

  static PdfTrueTypeFont _font(
      Map<String, PdfTrueTypeFont> fonts, bool arabic, bool heading) {
    final key = arabic ? 'ar' : 'la';
    return fonts[heading ? '${key}H' : key]!;
  }

  /// Splits [text] into lines of words whose measured width fits [maxWidth]. A word is never
  /// split, so an empty paragraph still makes one blank line.
  static List<String> _wrap(
      String text, double Function(String line) measure, double maxWidth) {
    final words = text.split(' ');
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      final candidate = current.isEmpty ? word : '$current $word';
      if (current.isNotEmpty && measure(candidate) > maxWidth) {
        lines.add(current);
        current = word;
      } else {
        current = candidate;
      }
    }
    lines.add(current);
    return lines;
  }
}
