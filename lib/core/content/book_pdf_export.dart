import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Renders Unicode/Arabic text through Flutter before embedding page images in PDF.
/// PDF is visually readable, but its rasterized text is not searchable/selectable.
class BookPdfExport {
  static Future<Uint8List> render(String text,
      {String template = 'أكاديمي'}) async {
    final document = PdfDocument();
    try {
      final lines = text.split('\n');
      const pageWidth = 595.0;
      const pageHeight = 842.0;
      const margin = 48.0;
      const scale = 1.5;
      final dark = template == 'ليلي';
      final ink = dark ? Colors.white : const Color(0xff19283c);
      final paper = dark ? const Color(0xff182233) : Colors.white;
      final chunks = <List<_PageLine>>[];
      var current = <_PageLine>[];
      var used = 0.0;
      for (final line in lines) {
        final isHeading = line.startsWith('#');
        final content =
            isHeading ? line.replaceFirst(RegExp(r'^#+\s*'), '') : line;
        final painter = TextPainter(
          text: TextSpan(
              text: content.isEmpty ? ' ' : content,
              style: TextStyle(
                  fontSize: isHeading ? 19 : 12.5,
                  height: 1.55,
                  fontWeight: isHeading ? FontWeight.bold : FontWeight.normal,
                  color: ink)),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
        )..layout(maxWidth: pageWidth - 2 * margin);
        final height = painter.height + (isHeading ? 13 : 5);
        if (used + height > pageHeight - margin * 2 && current.isNotEmpty) {
          chunks.add(current);
          current = [];
          used = 0;
        }
        current.add(_PageLine(painter, height));
        used += height;
      }
      if (current.isNotEmpty) chunks.add(current);
      if (chunks.isEmpty) throw const FormatException('لا يوجد نص للتصدير');
      for (var i = 0; i < chunks.length; i++) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.scale(scale);
        canvas.drawColor(paper, BlendMode.src);
        var y = margin;
        for (final line in chunks[i]) {
          line.painter.paint(
              canvas, Offset(pageWidth - margin - line.painter.width, y));
          y += line.height;
        }
        final footer = TextPainter(
            text: TextSpan(
                text: '${i + 1} / ${chunks.length}',
                style: TextStyle(fontSize: 10, color: ink)),
            textDirection: TextDirection.ltr)
          ..layout();
        footer.paint(
            canvas, Offset((pageWidth - footer.width) / 2, pageHeight - 32));
        final picture = recorder.endRecording();
        final image = await picture.toImage(
            (pageWidth * scale).round(), (pageHeight * scale).round());
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        if (bytes == null) throw StateError('تعذر رسم صفحة PDF');
        final page = document.pages.add();
        page.graphics.drawImage(
            PdfBitmap(bytes.buffer.asUint8List()),
            Rect.fromLTWH(
                0, 0, page.getClientSize().width, page.getClientSize().height));
      }
      return Uint8List.fromList(await document.save());
    } finally {
      document.dispose();
    }
  }
}

class _PageLine {
  const _PageLine(this.painter, this.height);
  final TextPainter painter;
  final double height;
}
