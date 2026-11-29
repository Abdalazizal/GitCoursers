/// Offline, deterministic book structuring. It never invents or rewrites facts.
class BookRestoration {
  const BookRestoration(
      {required this.markdown,
      required this.chapters,
      required this.warnings,
      required this.original});
  final String markdown;
  final List<String> chapters;
  final List<String> warnings;
  final String original;
}

class BookRestorer {
  static BookRestoration restore(
      {required String title,
      required String source,
      String author = '',
      bool includeStudyPrompts = true}) {
    final cleanTitle = title.trim();
    final original = source;
    if (cleanTitle.isEmpty || source.trim().isEmpty) {
      throw const FormatException('عنوان الكتاب ونصه مطلوبان');
    }
    final normalized = source
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'[\t ]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    final lines = normalized.split('\n');
    final chapters = <String>[];
    final warnings = <String>[];
    final body = StringBuffer();
    final heading = RegExp(
        r'^(?:الفصل|الباب|الوحدة|القسم|Chapter|Part|Unit)\s+.{1,95}$',
        caseSensitive: false);
    final subheading = RegExp(
        r'^(?:الدرس|المبحث|المطلب|Lesson|Section)\s+.{1,95}$',
        caseSensitive: false);
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        body.writeln();
        continue;
      }
      if (heading.hasMatch(trimmed)) {
        chapters.add(trimmed);
        body.writeln('\n## ${_escapeHeading(trimmed)}\n');
      } else if (subheading.hasMatch(trimmed)) {
        body.writeln('\n### ${_escapeHeading(trimmed)}\n');
      } else {
        body.writeln(trimmed);
      }
    }
    if (chapters.isEmpty) {
      warnings.add('لم تُكتشف عناوين فصول واضحة؛ راجع التقسيم يدوياً.');
    }
    if (normalized.contains('�')) {
      warnings
          .add('النص يحتوي رموزاً تالفة؛ قد يحتاج إلى مراجعة المصدر أو OCR.');
    }
    if (normalized.length > 100000) {
      warnings.add('الكتاب كبير؛ راجع المعاينة والأداء قبل الحفظ.');
    }
    final output = StringBuffer('# ${_escapeHeading(cleanTitle)}\n\n');
    if (author.trim().isNotEmpty) {
      output.writeln('**المؤلف:** ${author.trim()}\n');
    }
    output.writeln(
        '> نسخة منسقة آلياً بقواعد محلية. لا تدقيق علمي ولا تصحيح للنص الأصلي.\n');
    if (chapters.isNotEmpty) {
      output.writeln('## الفهرس\n');
      for (var i = 0; i < chapters.length; i++) {
        output.writeln('${i + 1}. ${chapters[i]}');
      }
      output.writeln();
    }
    output.writeln('---\n');
    output.writeln(body.toString().trim());
    if (includeStudyPrompts) {
      output.writeln('\n\n---\n## مساحة دراسة إضافية (ليست جزءاً من المصدر)\n');
      output.writeln('- ما الأفكار الأساسية في هذا الفصل؟');
      output.writeln('- ما التطبيق العملي لهذه الأفكار؟');
      output.writeln('- ما الأسئلة التي تحتاج إلى بحث أو تحقق؟');
    }
    return BookRestoration(
        markdown: output.toString(),
        chapters: chapters,
        warnings: warnings,
        original: original);
  }

  static String _escapeHeading(String value) =>
      value.replaceAll('\n', ' ').trim();
}
