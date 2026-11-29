import 'dart:typed_data';

import 'knowledge_studio.dart';
import '../catalog/section_records.dart';

/// Result of comparing two versions: which metadata fields differ, and a line diff of the text.
/// [coarse] is true when the changed lines exceed the limit: then every old line is shown as
/// removed and every new line as added, so the merge can take a whole text but not single lines.
typedef VersionDiff = ({
  List<String> changedFields,
  List<({String op, String text})> lines,
  bool coarse
});

/// Version history helpers. Revisions are stored by [KnowledgeStudio.revise]; this file only
/// reads them. It does not record who edited: the knowledge store has no local user identity, so
/// the history shows when each version was saved and its source, and nothing about the editor.
class KnowledgeVersions {
  const KnowledgeVersions._();

  /// Lines allowed per text. Lines shared at the start and end are skipped before the costly
  /// part of the comparison, which is limited by [maxChangedLines].
  static const maxCompareLines = 5000;

  /// Changed lines allowed in the middle (the edit distance). Its cost grows with this number,
  /// not with the square of the text length.
  static const maxChangedLines = 3000;
  static const compareFields = ['title', 'folder', 'tags', 'sourceRef'];
  static const fieldLabels = {
    'title': 'العنوان',
    'folder': 'المجلد',
    'tags': 'الوسوم',
    'sourceRef': 'المصدر',
  };

  /// Every version, newest first. The current version carries `current: true`.
  static List<Map<String, dynamic>> timeline(Map<String, dynamic> doc) {
    final all = <Map<String, dynamic>>[
      {...doc, 'current': true},
      for (final r in doc['revisions'] as List)
        {...(r as Map).cast<String, dynamic>(), 'current': false},
    ];
    all.sort((a, b) => (b['version'] as int).compareTo(a['version'] as int));
    return all;
  }

  /// The version with [version] as its number, or null when no such version exists.
  static Map<String, dynamic>? snapshot(
          Map<String, dynamic> doc, int version) =>
      timeline(doc).where((v) => v['version'] == version).firstOrNull;

  /// Compares [a] with [b]. Throws [StateError] when a version is missing, and
  /// [FormatException] when the text is longer than [maxCompareLines] lines.
  static VersionDiff compare(Map<String, dynamic> doc, int a, int b) {
    final left = snapshot(doc, a);
    final right = snapshot(doc, b);
    if (left == null || right == null) {
      throw StateError('الإصدار المطلوب غير موجود');
    }
    final changed = <String>[];
    for (final f in compareFields) {
      final same = f == 'tags'
          ? _sameSet(left['tags'] as List, right['tags'] as List)
          : '${left[f]}' == '${right[f]}';
      if (!same) changed.add(f);
    }
    final la = (left['markdown'] as String).split('\n');
    final lb = (right['markdown'] as String).split('\n');
    if (la.length > maxCompareLines || lb.length > maxCompareLines) {
      throw FormatException(
          'النص أطول من الحد المسموح للمقارنة ($maxCompareLines سطرًا)');
    }
    try {
      return (changedFields: changed, lines: diffLines(la, lb), coarse: false);
    } on FormatException {
      return (
        changedFields: changed,
        lines: [
          for (final l in la) (op: '-', text: l),
          for (final l in lb) (op: '+', text: l),
        ],
        coarse: true,
      );
    }
  }

  /// Metadata after a merge: each field comes from [b], or from [a] when it is in [takeOld].
  static Map<String, dynamic> mergedFields(
      Map<String, dynamic> doc, int a, int b, Set<String> takeOld) {
    final from = snapshot(doc, a);
    final to = snapshot(doc, b);
    if (from == null || to == null) {
      throw StateError('الإصدار المطلوب غير موجود');
    }
    return {
      for (final f in compareFields) f: takeOld.contains(f) ? from[f] : to[f]
    };
  }

  static bool _sameSet(List a, List b) {
    final x = {for (final t in a) SectionRecords.normalized('$t')};
    final y = {for (final t in b) SectionRecords.normalized('$t')};
    return x.length == y.length && x.every(y.contains);
  }

  /// Text after the chosen changes. Unchanged lines always stay. A line removed from the older
  /// version is kept only when its index is in [takeOld]. A line added in the newer version is
  /// kept unless its index is in [takeOld]. With an empty [takeOld] the newer text is returned.
  static String mergeText(
      List<({String op, String text})> lines, Set<int> takeOld) {
    final out = <String>[];
    for (var k = 0; k < lines.length; k++) {
      final l = lines[k];
      final keep = switch (l.op) {
        '-' => takeOld.contains(k),
        '+' => !takeOld.contains(k),
        _ => true,
      };
      if (keep) out.add(l.text);
    }
    return out.join('\n');
  }

  /// Ordered line diff. Lines shared at the start and at the end are kept as they are. The
  /// changed middle is compared with Myers' greedy algorithm, whose cost grows with the number
  /// of changed lines ([maxChangedLines]). Unchanged lines are `' '`, removed lines `'-'`, added
  /// lines `'+'`. A removed line comes before an added line at the same point.
  static List<({String op, String text})> diffLines(
      List<String> a, List<String> b) {
    var head = 0;
    while (head < a.length && head < b.length && a[head] == b[head]) {
      head++;
    }
    var tail = 0;
    while (tail < a.length - head &&
        tail < b.length - head &&
        a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
      tail++;
    }
    final middle = _myers(
        a.sublist(head, a.length - tail), b.sublist(head, b.length - tail));
    return [
      for (var k = 0; k < head; k++) (op: ' ', text: a[k]),
      ...middle,
      for (var k = a.length - tail; k < a.length; k++) (op: ' ', text: a[k]),
    ];
  }

  /// Myers' O(ND) greedy diff. [snaps] keeps, for each step d, the furthest reach on every
  /// diagonal k in [-d, d], so the path can be walked back. Memory grows with the square of the
  /// changed lines, which is why the search stops at [maxChangedLines].
  static List<({String op, String text})> _myers(
      List<String> a, List<String> b) {
    final n = a.length, m = b.length;
    if (n == 0 && m == 0) return [];
    final max = n + m;
    final offset = max + 1;
    final v = Int32List(2 * max + 4);
    final snaps = <Int32List>[];
    var found = -1;
    for (var d = 0; d <= max; d++) {
      if (d > maxChangedLines) {
        throw FormatException(
            'الجزء المتغير أكبر من الحد المسموح للمقارنة ($maxChangedLines سطرًا)');
      }
      for (var k = -d; k <= d; k += 2) {
        final int x0 =
            (k == -d || (k != d && v[k - 1 + offset] < v[k + 1 + offset]))
                ? v[k + 1 + offset]
                : v[k - 1 + offset] + 1;
        var x = x0;
        var y = x - k;
        while (x < n && y < m && a[x] == b[y]) {
          x++;
          y++;
        }
        v[k + offset] = x;
        if (x >= n && y >= m) {
          found = d;
          break;
        }
      }
      if (found >= 0) break;
      snaps.add(
          Int32List.fromList([for (var k = -d; k <= d; k++) v[k + offset]]));
    }
    final rev = <({String op, String text})>[];
    var x = n, y = m;
    for (var d = found; d > 0; d--) {
      final prev = snaps[d - 1];
      final pd = d - 1;
      final k = x - y;
      final prevK = (k == -d || (k != d && prev[k - 1 + pd] < prev[k + 1 + pd]))
          ? k + 1
          : k - 1;
      final prevX = prev[prevK + pd];
      final prevY = prevX - prevK;
      while (x > prevX && y > prevY) {
        rev.add((op: ' ', text: a[x - 1]));
        x--;
        y--;
      }
      if (x == prevX) {
        rev.add((op: '+', text: b[prevY]));
      } else {
        rev.add((op: '-', text: a[prevX]));
      }
      x = prevX;
      y = prevY;
    }
    while (x > 0 && y > 0) {
      rev.add((op: ' ', text: a[x - 1]));
      x--;
      y--;
    }
    return rev.reversed.toList();
  }
}

/// Optional name typed on this device and stored with each new revision. It is not checked and
/// proves nothing about who edited: the app has no accounts or local user identity.
class KnowledgeEditor {
  const KnowledgeEditor._();

  static const key = 'knowledge_editor_label_v1';

  static String clean(String? raw) => (raw ?? '').trim();

  static String? validate(String value) =>
      value.length > KnowledgeStudio.maxEditorLength
          ? 'اسم المحرر أطول من ${KnowledgeStudio.maxEditorLength} حرفًا'
          : null;
}
