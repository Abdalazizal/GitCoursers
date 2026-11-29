/// Deterministic offline lesson structuring; not generative AI or OCR.
class LessonBuilder {
  static List<String> paragraphs(String source) => source
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'\n\s*\n'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  static String build(String title, String source) {
    final parts = paragraphs(source);
    if (parts.isEmpty) throw const FormatException('النص فارغ');
    final out = StringBuffer('# ${title.trim()}\n\n');
    out.writeln('## أهداف التعلم');
    out.writeln('- فهم الأفكار الأساسية في هذا الدرس.');
    out.writeln('- ربط المعرفة بأمثلة من الواقع.\n');
    out.writeln('## المحتوى الأصلي المنظم');
    for (final part in parts) {
      if (part.length < 85 &&
          !part.contains('\n') &&
          (part.startsWith('الفصل') ||
              part.startsWith('الوحدة') ||
              part.startsWith('درس ') ||
              part.endsWith(':'))) {
        out.writeln('\n### $part\n');
      } else {
        out.writeln('\n$part\n');
      }
    }
    out.writeln('\n## تطبيق عملي (يملؤه المعلم أو الطالب)');
    out.writeln('المشكلة: ...\nالخطوات: ...\nالنتيجة: ...\n');
    out.writeln('## أسئلة للفهم (قالب غير مولّد آلياً)');
    out.writeln('1. ما الفكرة الأساسية في الدرس؟');
    out.writeln('2. كيف تطبق ما تعلمته في موقف عملي؟');
    out.writeln('3. ما النقاط التي تحتاج إلى مراجعة؟');
    out.writeln(
        '\n> ملاحظة: النص الأصلي لم يُصحَّح علمياً أو يُلخَّص باستخدام نموذج ذكاء اصطناعي.');
    return out.toString();
  }
}
