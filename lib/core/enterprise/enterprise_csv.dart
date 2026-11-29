import '../export/safe_csv.dart';

/// Excel/LibreOffice-compatible RFC4180 text export with formula injection
/// mitigation. Always treat exported user-entered fields as untrusted data.
class EnterpriseCsv {
  static String cell(Object? data) => SafeCsv.cell(data);

  static String encode(
      {required List<String> fields,
      required List<Map<String, dynamic>> records}) {
    final rows = <List<Object?>>[
      ['id', 'title', 'status', 'updatedAt', ...fields],
      for (final record in records)
        [
          record['id'],
          record['title'],
          record['status'],
          record['updatedAt'],
          for (final key in fields) (record['values'] as Map?)?[key],
        ],
    ];
    return '\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}';
  }
}
