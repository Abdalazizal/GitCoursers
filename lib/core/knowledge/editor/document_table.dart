/// Simple Markdown table with loss-aware editing. Unsupported cell syntax is
/// rejected rather than rewritten. All operations return immutable snapshots.
class DocumentTable {
  DocumentTable._(List<List<String>> rows, List<String> alignment)
      : rows = List.unmodifiable(rows.map((r) => List<String>.unmodifiable(r))),
        alignment = List.unmodifiable(alignment);
  static const maxColumns = 12, maxBodyRows = 100, maxCellLength = 500;
  static const alignments = {'default', 'left', 'center', 'right'};
  final List<List<String>> rows; // row 0 is the header
  final List<String> alignment;
  int get columns => alignment.length;
  int get bodyRows => rows.length - 1;
  static bool validCell(String v) =>
      v.length <= maxCellLength && !RegExp(r'[|`\\\r\n]').hasMatch(v);
  factory DocumentTable.checked(
      List<List<String>> rows, List<String> alignment) {
    if (alignment.isEmpty ||
        alignment.length > maxColumns ||
        alignment.any((a) => !alignments.contains(a)) ||
        rows.isEmpty ||
        rows.length > maxBodyRows + 1 ||
        rows.any((r) =>
            r.length != alignment.length || r.any((v) => !validCell(v)))) {
      throw const FormatException('جدول غير صالح أو يتجاوز الحدود المدعومة.');
    }
    return DocumentTable._(rows, alignment);
  }
  factory DocumentTable.blank(int columns, int bodyRows) {
    if (columns < 1 ||
        columns > maxColumns ||
        bodyRows < 0 ||
        bodyRows > maxBodyRows) {
      throw const FormatException('أبعاد جدول غير صالحة.');
    }
    return DocumentTable.checked([
      List.generate(columns, (i) => 'عنوان ${i + 1}'),
      ...List.generate(bodyRows, (_) => List.filled(columns, ''))
    ], List.filled(columns, 'default'));
  }
  List<List<String>> copyRows() => rows.map((r) => List<String>.of(r)).toList();
  DocumentTable cell(int row, int col, String value) {
    final next = copyRows();
    next[row][col] = value;
    return DocumentTable.checked(next, alignment);
  }

  DocumentTable align(int col, String value) {
    final next = [...alignment];
    next[col] = value;
    return DocumentTable.checked(rows, next);
  }

  DocumentTable addRow() {
    return DocumentTable.checked(
        [...rows, List.filled(columns, '')], alignment);
  }

  DocumentTable removeRow(int row) {
    if (row < 1 || row >= rows.length) {
      throw const FormatException('لا يمكن حذف رأس الجدول.');
    }
    return DocumentTable.checked(copyRows()..removeAt(row), alignment);
  }

  DocumentTable moveRow(int from, int to) {
    if (from < 1 || to < 1 || from >= rows.length || to >= rows.length) {
      throw const FormatException('موضع صف غير صالح.');
    }
    final next = copyRows();
    final value = next.removeAt(from);
    next.insert(to, value);
    return DocumentTable.checked(next, alignment);
  }

  DocumentTable addColumn() {
    return DocumentTable.checked([
      for (var i = 0; i < rows.length; i++)
        [...rows[i], i == 0 ? 'عنوان ${columns + 1}' : '']
    ], [
      ...alignment,
      'default'
    ]);
  }

  DocumentTable removeColumn(int column) {
    if (columns <= 1 || column < 0 || column >= columns) {
      throw const FormatException('احتفظ بعمود واحد على الأقل.');
    }
    return DocumentTable.checked([
      for (final r in rows) ([...r]..removeAt(column))
    ], [...alignment]..removeAt(column));
  }

  DocumentTable moveColumn(int from, int to) {
    if (from < 0 || to < 0 || from >= columns || to >= columns) {
      throw const FormatException('موضع عمود غير صالح.');
    }
    List<T> move<T>(List<T> values) {
      final next = [...values];
      final v = next.removeAt(from);
      next.insert(to, v);
      return next;
    }

    return DocumentTable.checked(
        rows.map((r) => move<String>(r)).toList(), move(alignment));
  }

  String markdown({String newline = '\n'}) {
    String line(List<String> r) => '| ${r.map((v) => v.trim()).join(' | ')} |';
    final separator = alignment
        .map((a) => switch (a) {
              'left' => ':---',
              'center' => ':---:',
              'right' => '---:',
              _ => '---'
            })
        .toList();
    return [line(rows.first), line(separator), ...rows.skip(1).map(line)]
        .join(newline);
  }
}
