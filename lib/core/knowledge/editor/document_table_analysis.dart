import 'document_table.dart';

class DocumentColumnAnalysis {
  const DocumentColumnAnalysis(this.count, this.blank, this.numeric,
      this.invalid, this.distinct, this.sum, this.min, this.max);
  final int count, blank, numeric, invalid, distinct;
  final double? sum, min, max;
  double? get average => sum == null || numeric == 0 ? null : sum! / numeric;
  factory DocumentColumnAnalysis.inspect(DocumentTable t, int column) {
    if (column < 0 || column >= t.columns) {
      throw const FormatException('عمود غير صالح.');
    }
    final values = t.rows.skip(1).map((r) => r[column].trim()).toList(),
        unique = <String>{};
    var blank = 0, numeric = 0, invalid = 0;
    double sum = 0;
    double? min, max;
    for (final v in values) {
      if (v.isEmpty) {
        blank++;
        continue;
      }
      unique.add(v);
      final n = double.tryParse(v);
      if (n == null || !n.isFinite) {
        invalid++;
        continue;
      }
      numeric++;
      sum += n;
      min = min == null || n < min ? n : min;
      max = max == null || n > max ? n : max;
    }
    return DocumentColumnAnalysis(values.length, blank, numeric, invalid,
        unique.length, numeric == 0 || !sum.isFinite ? null : sum, min, max);
  }

  /// Remove exact duplicates using selected column keys; retain the first row.
  static DocumentTable deduplicate(DocumentTable t, Set<int> columns) {
    if (columns.isEmpty || columns.any((c) => c < 0 || c >= t.columns)) {
      throw const FormatException('حدد أعمدة المطابقة.');
    }
    final ordered = columns.toList()..sort(),
        keys = <String>{},
        rows = <List<String>>[t.rows.first];
    for (final row in t.rows.skip(1)) {
      final key = ordered.map((c) => '${row[c].length}:${row[c]}').join();
      if (keys.add(key)) rows.add(row);
    }
    return DocumentTable.checked(rows, t.alignment);
  }

  static DocumentTable transpose(DocumentTable t) {
    if (t.rows.length > DocumentTable.maxColumns ||
        t.columns - 1 > DocumentTable.maxBodyRows) {
      throw const FormatException('تبديل المحاور يتجاوز حدود الجدول.');
    }
    return DocumentTable.checked([
      for (var c = 0; c < t.columns; c++) [for (final row in t.rows) row[c]]
    ], List.filled(t.rows.length, 'default'));
  }

  static DocumentTable replace(DocumentTable t, int column, Set<int> rows,
      String query, String replacement) {
    if (column < 0 ||
        column >= t.columns ||
        rows.isEmpty ||
        rows.any((r) => r < 1 || r > t.bodyRows) ||
        query.isEmpty ||
        query.length > DocumentTable.maxCellLength ||
        replacement.length > DocumentTable.maxCellLength) {
      throw const FormatException('حدود الاستبدال غير صالحة.');
    }
    final next = t.copyRows();
    for (final r in rows) {
      final value = next[r][column].replaceAll(query, replacement);
      if (!DocumentTable.validCell(value)) {
        throw const FormatException('النتيجة تتجاوز حدود الخلية.');
      }
      next[r][column] = value;
    }
    return DocumentTable.checked(next, t.alignment);
  }
}
