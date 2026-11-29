/// Bounded line comparison; never modifies either original document.
class DocumentLineChange {
  const DocumentLineChange(this.kind, this.text);
  final String kind, text;
}

class DocumentLineDifference {
  const DocumentLineDifference(
      this.changes, this.commonPrefix, this.commonSuffix, this.truncated);
  final List<DocumentLineChange> changes;
  final int commonPrefix, commonSuffix;
  final bool truncated;
  static DocumentLineDifference compare(String cloud, String local) {
    final a = cloud.split('\n'), b = local.split('\n');
    var prefix = 0, suffix = 0;
    while (prefix < a.length && prefix < b.length && a[prefix] == b[prefix]) {
      prefix++;
    }
    while (suffix < a.length - prefix &&
        suffix < b.length - prefix &&
        a[a.length - 1 - suffix] == b[b.length - 1 - suffix]) {
      suffix++;
    }
    final left = a.sublist(prefix, a.length - suffix),
        right = b.sublist(prefix, b.length - suffix);
    if (left.length > 200 || right.length > 200) {
      return DocumentLineDifference([
        for (final line in left.take(80)) DocumentLineChange('cloud', line),
        for (final line in right.take(80)) DocumentLineChange('local', line)
      ], prefix, suffix, true);
    }
    final table = List.generate(
        left.length + 1, (_) => List<int>.filled(right.length + 1, 0));
    for (var i = left.length - 1; i >= 0; i--) {
      for (var j = right.length - 1; j >= 0; j--) {
        final down = table[i + 1][j], across = table[i][j + 1];
        table[i][j] = left[i] == right[j]
            ? table[i + 1][j + 1] + 1
            : down >= across
                ? down
                : across;
      }
    }
    final changes = <DocumentLineChange>[];
    var i = 0, j = 0;
    while (i < left.length || j < right.length) {
      if (i < left.length && j < right.length && left[i] == right[j]) {
        changes.add(DocumentLineChange('same', left[i]));
        i++;
        j++;
      } else if (i < left.length &&
          (j == right.length || table[i + 1][j] >= table[i][j + 1])) {
        changes.add(DocumentLineChange('cloud', left[i++]));
      } else {
        changes.add(DocumentLineChange('local', right[j++]));
      }
    }
    return DocumentLineDifference(changes, prefix, suffix, false);
  }
}
