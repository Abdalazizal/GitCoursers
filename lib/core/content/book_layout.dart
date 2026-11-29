/// A reversible, deterministic layout model. No source content is silently rewritten.
class BookChapter {
  const BookChapter({required this.heading, required this.body});
  final String heading;
  final String body;
}

class BookLayout {
  static List<BookChapter> parse(String markdown) {
    final lines = markdown.replaceAll('\r\n', '\n').split('\n');
    final chapters = <BookChapter>[];
    var heading = 'مقدمة';
    final body = StringBuffer();
    void flush() {
      if (body.toString().trim().isNotEmpty) {
        chapters
            .add(BookChapter(heading: heading, body: body.toString().trim()));
      }
      body.clear();
    }

    for (final line in lines) {
      if (RegExp(r'^#{1,3}\s+').hasMatch(line)) {
        flush();
        heading = line.replaceFirst(RegExp(r'^#{1,3}\s+'), '').trim();
      } else {
        body.writeln(line);
      }
    }
    flush();
    return chapters;
  }

  static String compose(List<BookChapter> chapters,
      {required String title,
      String author = '',
      String template = 'أكاديمي'}) {
    final output = StringBuffer('# ${title.trim()}\n\n');
    if (author.trim().isNotEmpty) {
      output.writeln('**المؤلف:** ${author.trim()}\n');
    }
    output.writeln('> قالب: $template — راجع المحتوى قبل النشر.\n');
    output.writeln('## الفهرس\n');
    for (var i = 0; i < chapters.length; i++) {
      output.writeln('${i + 1}. ${chapters[i].heading}');
    }
    output.writeln('\n---\n');
    for (final chapter in chapters) {
      output.writeln('## ${chapter.heading}\n\n${chapter.body}\n');
    }
    return output.toString();
  }
}
