/// One rendered block of a summary preview.
class MarkdownBlock {
  const MarkdownBlock(this.kind,
      {this.text = '',
      this.level = 0,
      this.rows = const [],
      this.alignment = const []});

  /// heading, paragraph, bullet, numbered, quote, code, formula, table, rule.
  final String kind;
  final String text;

  /// Heading level 1 to 6; zero for other kinds.
  final int level;

  /// Table cells, one list per row; the separator row is dropped.
  final List<List<String>> rows;
  final List<String> alignment;
}

/// Small Markdown reader for the preview. It covers the forms the toolbar inserts
/// and common plain Markdown. It never runs code and never loads images.
class MarkdownPreview {
  const MarkdownPreview._();

  static List<MarkdownBlock> parse(String source) {
    final lines = source.replaceAll('\r\n', '\n').split('\n');
    final blocks = <MarkdownBlock>[];
    final paragraph = <String>[];
    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(MarkdownBlock('paragraph', text: paragraph.join(' ')));
      paragraph.clear();
    }

    final fence = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();
      final opening = fence.firstMatch(line);
      if (opening != null) {
        flushParagraph();
        final body = <String>[];
        i++;
        final delimiter = opening.group(1)!;
        while (i < lines.length) {
          final closing = fence.firstMatch(lines[i]);
          if (closing != null &&
              closing.group(1)!.startsWith(delimiter) &&
              closing.group(2)!.trim().isEmpty) {
            break;
          }
          body.add(lines[i]);
          i++;
        }
        i++; // skip the closing fence; an unclosed fence runs to the end
        blocks.add(MarkdownBlock('code', text: body.join('\n')));
        continue;
      }
      if (trimmed == r'$$') {
        flushParagraph();
        final body = <String>[];
        i++;
        while (i < lines.length && lines[i].trim() != r'$$') {
          body.add(lines[i]);
          i++;
        }
        i++;
        blocks.add(MarkdownBlock('formula', text: body.join('\n').trim()));
        continue;
      }
      if (trimmed.startsWith('|')) {
        flushParagraph();
        final rows = <List<String>>[];
        List<String> alignment = const [];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final cells = lines[i]
              .trim()
              .replaceAll(RegExp(r'^\||\|$'), '')
              .split('|')
              .map((c) => c.trim())
              .toList();
          final isSeparator =
              cells.every((c) => RegExp(r'^:?-{1,}:?$').hasMatch(c));
          if (!isSeparator) {
            rows.add(cells);
          } else if (rows.length == 1 &&
              alignment.isEmpty &&
              cells.length == rows.first.length) {
            alignment = cells
                .map((v) => v.startsWith(':')
                    ? (v.endsWith(':') ? 'center' : 'left')
                    : v.endsWith(':')
                        ? 'right'
                        : 'default')
                .toList();
          }
          i++;
        }
        blocks.add(MarkdownBlock('table', rows: rows, alignment: alignment));
        continue;
      }
      if (trimmed.isEmpty) {
        flushParagraph();
      } else if (RegExp(r'^#{1,6} ').hasMatch(trimmed)) {
        flushParagraph();
        final level = RegExp(r'^#+').firstMatch(trimmed)!.group(0)!.length;
        blocks.add(MarkdownBlock('heading',
            level: level, text: trimmed.substring(level).trim()));
      } else if (trimmed == '---' || trimmed == '***') {
        flushParagraph();
        blocks.add(const MarkdownBlock('rule'));
      } else if (RegExp(r'^[-*] ').hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(MarkdownBlock('bullet', text: trimmed.substring(2).trim()));
      } else if (RegExp(r'^\d+\. ').hasMatch(trimmed)) {
        flushParagraph();
        // The number is kept in the text so the preview shows the author's numbering.
        blocks.add(MarkdownBlock('numbered', text: trimmed));
      } else if (trimmed.startsWith('> ')) {
        flushParagraph();
        blocks.add(MarkdownBlock('quote', text: trimmed.substring(2).trim()));
      } else {
        paragraph.add(trimmed);
      }
      i++;
    }
    flushParagraph();
    return blocks;
  }

  /// Splits one line of text into spans for bold, italic and inline code.
  /// Unmatched or empty markers stay as plain text. An underscore only opens or
  /// closes italics at a word boundary, so snake_case words are left alone.
  static List<MarkdownSpan> inline(String text) {
    final out = <MarkdownSpan>[];
    final plain = StringBuffer();
    void flush() {
      if (plain.isEmpty) return;
      out.add(MarkdownSpan(plain.toString()));
      plain.clear();
    }

    bool isWordChar(String ch) =>
        RegExp(r'[A-Za-z0-9\u0600-\u06FF]').hasMatch(ch);

    var i = 0;
    while (i < text.length) {
      if (text.startsWith('**', i)) {
        final close = text.indexOf('**', i + 2);
        if (close > i + 2) {
          flush();
          out.add(MarkdownSpan(text.substring(i + 2, close), bold: true));
          i = close + 2;
          continue;
        }
      }
      if (text[i] == '`') {
        final close = text.indexOf('`', i + 1);
        if (close > i + 1) {
          flush();
          out.add(MarkdownSpan(text.substring(i + 1, close), code: true));
          i = close + 1;
          continue;
        }
      }
      if (text[i] == '_' && (i == 0 || !isWordChar(text[i - 1]))) {
        final close = text.indexOf('_', i + 1);
        final endsWord = close + 1 < text.length && isWordChar(text[close + 1]);
        if (close > i + 1 &&
            !endsWord &&
            text[i + 1] != ' ' &&
            text[close - 1] != ' ') {
          flush();
          out.add(MarkdownSpan(text.substring(i + 1, close), italic: true));
          i = close + 1;
          continue;
        }
      }
      plain.write(text[i]);
      i++;
    }
    flush();
    return out;
  }
}

/// A piece of inline text with its emphasis.
class MarkdownSpan {
  const MarkdownSpan(this.text,
      {this.bold = false, this.italic = false, this.code = false});
  final String text;
  final bool bold;
  final bool italic;
  final bool code;
}
