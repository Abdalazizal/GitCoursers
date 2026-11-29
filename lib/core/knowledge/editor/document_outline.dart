class DocumentHeading {
  const DocumentHeading(this.title, this.level, this.offset);
  final String title;
  final int level, offset;
}

/// Recognizes ATX headings outside fenced code and formula blocks.
class DocumentOutline {
  static List<DocumentHeading> parse(String text) => scan(text).headings;
  static ({List<DocumentHeading> headings, bool balanced}) scan(String text) {
    final result = <DocumentHeading>[];
    final heading = RegExp(r'^ {0,3}(#{1,6})[ \t]+(.+?)\s*$');
    final fence = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
    String? delimiter;
    var formula = false;
    var offset = 0;
    for (final raw in text.split('\n')) {
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      final match = fence.firstMatch(line);
      if (delimiter != null) {
        if (match != null &&
            match.group(1)!.startsWith(delimiter) &&
            match.group(2)!.trim().isEmpty) {
          delimiter = null;
        }
      } else if (line.trim() == r'$$') {
        formula = !formula;
      } else if (!formula && match != null) {
        delimiter = match.group(1)!;
      } else if (!formula) {
        final h = heading.firstMatch(line);
        if (h != null) {
          result.add(DocumentHeading(h.group(2)!, h.group(1)!.length, offset));
        }
      }
      offset += raw.length + 1;
    }
    return (headings: result, balanced: delimiter == null && !formula);
  }
}
