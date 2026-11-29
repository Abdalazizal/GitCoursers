import 'document_outline.dart';
import 'document_statistics.dart';

class DocumentHealthIssue {
  const DocumentHealthIssue(this.code, this.message, this.offset);
  final String code, message;
  final int offset;
}

/// A read-only structural review, not an assessment of academic correctness.
class DocumentHealth {
  const DocumentHealth(
      this.stats, this.issues, this.totalIssues, this.balanced);
  final DocumentStatistics stats;
  final List<DocumentHealthIssue> issues;
  final int totalIssues;
  final bool balanced;
  bool get truncated => totalIssues > issues.length;
  factory DocumentHealth.inspect(String text) {
    final scan = DocumentOutline.scan(text), issues = <DocumentHealthIssue>[];
    int total = 0;
    void add(String code, String message, int offset) {
      total++;
      if (issues.length < 200) {
        issues.add(DocumentHealthIssue(code, message, offset));
      }
    }

    if (text.trim().isEmpty) add('empty', 'المحتوى فارغ.', 0);
    if (!scan.balanced) {
      add('unclosed', 'يوجد سياج كود أو كتلة معادلة غير مغلقة.', 0);
    }
    final seen = <String>{};
    int level = 0;
    for (final h in scan.headings) {
      if (h.level > level + 1) {
        add('heading_gap', 'انتقال غير متدرج إلى عنوان من المستوى ${h.level}.',
            h.offset);
      }
      final key = h.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (!seen.add(key)) {
        add('duplicate_heading', 'عنوان مكرر؛ راجع تنظيم الأقسام.', h.offset);
      }
      level = h.level;
    }
    return DocumentHealth(DocumentStatistics.fromText(text),
        List.unmodifiable(issues), total, scan.balanced);
  }
}
