import 'dart:math' show min;

import '../catalog/section_records.dart';

/// Arabic-aware text matching for knowledge search. A query matches when it appears exactly
/// after normalisation. Otherwise each of its words must match some word of the text, where a
/// word of four letters or more may differ by one edit (a missing, extra, wrong, or swapped
/// letter). Shorter words must match exactly. Highlighting maps matches back to the original
/// text.
class TextMatch {
  const TextMatch._();

  static const minFuzzyLength = 4;
  static final _harakat = RegExp(r'[ً-ٰٟـ]');

  /// One normalised character for [ch], or '' when it is dropped (a diacritic).
  static String charKey(String ch) {
    final lower = ch.toLowerCase();
    if (lower.length != 1) return ch;
    if (_harakat.hasMatch(lower)) return '';
    if ('أإآٱ'.contains(lower)) return 'ا';
    if (lower == 'ى') return 'ي';
    if (lower == 'ة') return 'ه';
    return lower;
  }

  /// Optimal string alignment distance: insert, delete, replace, or swap two adjacent letters.
  static int editDistance(String a, String b) {
    final n = a.length;
    final m = b.length;
    final d = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = 0; i <= n; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= m; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= n; i++) {
      for (var j = 1; j <= m; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var v =
            min(min(d[i - 1][j] + 1, d[i][j - 1] + 1), d[i - 1][j - 1] + cost);
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          v = min(v, d[i - 2][j - 2] + 1);
        }
        d[i][j] = v;
      }
    }
    return d[n][m];
  }

  /// Whether one normalised [word] matches one normalised query [token].
  static bool tokenMatches(String word, String token) {
    if (word == token) return true;
    if (token.length < minFuzzyLength) return false;
    return editDistance(word, token) <= 1;
  }

  /// True when [query] is found in [text], exactly or word by word with the tolerance above.
  /// An empty query matches everything.
  static bool matches(String text, String query) {
    final t = SectionRecords.normalized(text);
    final q = SectionRecords.normalized(query);
    if (q.isEmpty || t.contains(q)) return true;
    final words = t.split(' ');
    return q
        .split(' ')
        .every((token) => words.any((w) => tokenMatches(w, token)));
  }

  /// Spans of every exact, non-overlapping occurrence of [query] in [text], in order. Positions
  /// refer to the original text. Matching ignores diacritics and letter variants.
  static List<({int start, int end})> exactSpans(String text, String query) {
    final q = SectionRecords.normalized(query);
    if (q.isEmpty || text.isEmpty) return [];
    final norm = StringBuffer();
    final origin = <int>[];
    var lastSpace = false;
    for (var i = 0; i < text.length; i++) {
      var key = charKey(text[i]);
      if (key.isEmpty) continue;
      if (key.trim().isEmpty) key = ' ';
      if (key == ' ') {
        if (lastSpace) continue;
        lastSpace = true;
      } else {
        lastSpace = false;
      }
      norm.write(key);
      origin.add(i);
    }
    final n = norm.toString();
    final ranges = <({int start, int end})>[];
    var from = 0;
    while (true) {
      final idx = n.indexOf(q, from);
      if (idx < 0) break;
      ranges.add((start: origin[idx], end: origin[idx + q.length - 1] + 1));
      from = idx + q.length;
    }
    return ranges;
  }

  /// Splits [text] into runs, marking the parts that match [query]. An exact match is marked
  /// first. Without one, each word of the text that matches a query word is marked.
  static List<({String text, bool hit})> highlight(String text, String query) {
    final q = SectionRecords.normalized(query);
    if (q.isEmpty || text.isEmpty) return [(text: text, hit: false)];
    final ranges = exactSpans(text, query).toList();
    if (ranges.isEmpty) {
      final tokens = q.split(' ');
      var i = 0;
      while (i < text.length) {
        if (text[i].trim().isEmpty) {
          i++;
          continue;
        }
        var end = i;
        while (end < text.length && text[end].trim().isNotEmpty) {
          end++;
        }
        final word = SectionRecords.normalized(text.substring(i, end));
        if (tokens.any((t) => tokenMatches(word, t))) {
          ranges.add((start: i, end: end));
        }
        i = end;
      }
    }
    if (ranges.isEmpty) return [(text: text, hit: false)];
    final out = <({String text, bool hit})>[];
    var pos = 0;
    for (final r in ranges) {
      if (r.start > pos) {
        out.add((text: text.substring(pos, r.start), hit: false));
      }
      out.add((text: text.substring(r.start, r.end), hit: true));
      pos = r.end;
    }
    if (pos < text.length) out.add((text: text.substring(pos), hit: false));
    return out;
  }
}
