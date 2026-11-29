import 'document_table.dart';

/// Batch operations preserve the header, alignment, and original snapshot.
class DocumentTableBatch {
  static DocumentTable sort(DocumentTable table, int column,
      {bool descending = false, bool numeric = false}) {
    _column(table, column);
    final indexed = table.rows.skip(1).toList().asMap().entries.toList();
    if (numeric &&
        indexed.any((e) =>
            e.value[column].trim().isNotEmpty &&
            _number(e.value[column]) == null)) {
      throw const FormatException('يتضمن العمود قيمًا غير رقمية.');
    }
    indexed.sort((a, b) {
      final x = a.value[column].trim(), y = b.value[column].trim();
      if (x.isEmpty != y.isEmpty) return x.isEmpty ? 1 : -1;
      final c = numeric
          ? (_number(x) ?? 0).compareTo(_number(y) ?? 0)
          : x.toLowerCase().compareTo(y.toLowerCase());
      return c == 0
          ? a.key.compareTo(b.key)
          : descending
              ? -c
              : c;
    });
    return DocumentTable.checked(
        [table.rows.first, ...indexed.map((e) => e.value)], table.alignment);
  }

  static double? _number(String value) {
    final n = double.tryParse(value.trim());
    return n != null && n.isFinite ? n : null;
  }

  static void _column(DocumentTable t, int c) {
    if (c < 0 || c >= t.columns) throw const FormatException('عمود غير صالح.');
  }

  static DocumentTable fill(
      DocumentTable t, int column, Set<int> selected, String value) {
    _column(t, column);
    if (selected.isEmpty ||
        selected.any((r) => r < 1 || r > t.bodyRows) ||
        !DocumentTable.validCell(value)) {
      throw const FormatException('قيم أو صفوف غير صالحة.');
    }
    final rows = t.copyRows();
    for (final r in selected) {
      rows[r][column] = value;
    }
    return DocumentTable.checked(rows, t.alignment);
  }

  static DocumentTable remove(DocumentTable t, Set<int> selected) {
    if (selected.isEmpty || selected.any((r) => r < 1 || r > t.bodyRows)) {
      throw const FormatException('صفوف غير صالحة.');
    }
    return DocumentTable.checked([
      for (var i = 0; i < t.rows.length; i++)
        if (!selected.contains(i)) t.rows[i]
    ], t.alignment);
  }

  static DocumentTable duplicate(DocumentTable t, Set<int> selected) {
    if (selected.isEmpty ||
        selected.any((r) => r < 1 || r > t.bodyRows) ||
        t.bodyRows + selected.length > DocumentTable.maxBodyRows) {
      throw const FormatException('تجاوز عدد الصفوف المسموح.');
    }
    return DocumentTable.checked([
      for (var i = 0; i < t.rows.length; i++) ...[
        t.rows[i],
        if (selected.contains(i)) t.rows[i]
      ]
    ], t.alignment);
  }

  static Set<int> matching(DocumentTable t, String query, {int? column}) {
    if (column != null) _column(t, column);
    final q = query.trim().toLowerCase();
    return {
      for (var i = 1; i < t.rows.length; i++)
        if (q.isEmpty ||
            (column == null
                ? t.rows[i].any((c) => c.toLowerCase().contains(q))
                : t.rows[i][column].toLowerCase().contains(q)))
          i
    };
  }
}
