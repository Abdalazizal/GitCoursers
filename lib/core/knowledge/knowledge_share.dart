import 'dart:convert';

import 'knowledge_text_match.dart';

/// Read-only view copies of a summary, redacted locally. A copy is plain text or JSON that the
/// user copies or saves. It carries no link and no permission, and nothing is sent anywhere.
/// Sharing with named people, expiring links, and enforced read, comment, or edit permissions
/// need a server, and are not part of this file.
class KnowledgeShare {
  const KnowledgeShare._();

  static const format = 'smart_horizons_view_v1';
  static const notice =
      'نسخة عرض للقراءة فقط: نص منسوخ أو محفوظ محليًا، لا يتضمن رابطًا ولا صلاحيات، ولا يُرسل إلى أي جهة.';
  static const redactions = {
    'source': 'المصدر',
    'tags': 'الوسوم',
    'folder': 'المجلد',
    'dates': 'التواريخ',
    'history': 'رقم الإصدار',
  };
  static const maxTerms = 10;
  static const minTermLength = 2;
  static const marker = '[مُنقَّح]';

  /// Words the user asked to hide, split on commas. Each must be at least two letters, and no
  /// more than [maxTerms] are allowed.
  static List<String> parseTerms(String raw) {
    final terms = [for (final p in raw.split(RegExp(r'[,،]'))) p.trim()]
        .where((t) => t.isNotEmpty)
        .toList();
    if (terms.length > maxTerms) {
      throw FormatException('العدد الأقصى للعبارات المنقَّحة هو $maxTerms');
    }
    for (final t in terms) {
      if (t.length < minTermLength) {
        throw FormatException('العبارة «$t» أقصر من $minTermLength حروف');
      }
    }
    return terms;
  }

  static List<String> validateRedact(Set<String> keys) => [
        for (final k in keys)
          if (!redactions.containsKey(k)) 'تنقيح غير معروف: $k'
      ];

  /// Replaces every exact occurrence of any term with [marker]. Overlapping occurrences are
  /// merged into one marker. Matching ignores diacritics, like search.
  static String redactText(String text, List<String> terms) {
    if (terms.isEmpty || text.isEmpty) return text;
    final spans = [for (final t in terms) ...TextMatch.exactSpans(text, t)]
      ..sort((a, b) => a.start.compareTo(b.start));
    final merged = <({int start, int end})>[];
    for (final s in spans) {
      if (merged.isNotEmpty && s.start < merged.last.end) {
        if (s.end > merged.last.end) {
          merged[merged.length - 1] = (start: merged.last.start, end: s.end);
        }
      } else {
        merged.add(s);
      }
    }
    final out = StringBuffer();
    var pos = 0;
    for (final s in merged) {
      out.write(text.substring(pos, s.start));
      out.write(marker);
      pos = s.end;
    }
    out.write(text.substring(pos));
    return out.toString();
  }

  /// The Markdown copy. Each field is redacted only when asked. Terms are hidden everywhere
  /// the user's own text appears.
  static String viewMarkdown(Map<String, dynamic> doc,
      {Set<String> redact = const {}, List<String> terms = const []}) {
    String r(String s) => redactText(s, terms);
    final b = StringBuffer();
    b.writeln('> $notice');
    b.writeln();
    b.writeln('# ${r('${doc['title']}')}');
    final meta = <String>[
      if (!redact.contains('folder')) 'المجلد: ${r('${doc['folder']}')}',
      if (!redact.contains('tags'))
        'الوسوم: ${r((doc['tags'] as List).join('، '))}',
      if (!redact.contains('dates')) 'آخر تعديل: ${doc['updatedAt']}',
      if (!redact.contains('history')) 'الإصدار: ${doc['version']}',
    ];
    if (meta.isNotEmpty) b.writeln(meta.join(' | '));
    b.writeln();
    b.writeln(r('${doc['markdown']}'));
    final source = '${doc['sourceRef']}'.trim();
    if (!redact.contains('source') && source.isNotEmpty) {
      b.writeln();
      b.writeln('---');
      b.writeln('المصدر (أضافه المستخدم؛ غير محقق آليًا): ${r(source)}');
    }
    return b.toString();
  }

  /// The JSON copy, with the same redaction rules as [viewMarkdown]. The internal id is never
  /// included.
  static String viewJson(Map<String, dynamic> doc,
      {Set<String> redact = const {}, List<String> terms = const []}) {
    String r(String s) => redactText(s, terms);
    final out = <String, dynamic>{
      'format': format,
      'readOnly': true,
      'notice': notice,
      'title': r('${doc['title']}'),
      'markdown': r('${doc['markdown']}'),
      if (!redact.contains('folder')) 'folder': r('${doc['folder']}'),
      if (!redact.contains('tags'))
        'tags': [for (final t in doc['tags'] as List) r('$t')],
      if (!redact.contains('dates')) 'updatedAt': doc['updatedAt'],
      if (!redact.contains('history')) 'version': doc['version'],
      if (!redact.contains('source') && '${doc['sourceRef']}'.trim().isNotEmpty)
        'source': r('${doc['sourceRef']}'.trim()),
    };
    return const JsonEncoder.withIndent('  ').convert(out);
  }
}
