import 'document_table.dart';

/// Tab-separated clipboard data. No CSV formula evaluation or silent trimming.
class DocumentTableTransfer {
  static const maxChars = 620000;
  static DocumentTable parse(String text) {
    if (text.isEmpty || text.length > maxChars) {
      throw const FormatException('حجم بيانات الجدول غير صالح.');
    }
    final normalized = text.replaceAll('\r\n', '\n');
    if (normalized.contains('\r')) {
      throw const FormatException('فواصل الأسطر غير مدعومة.');
    }
    final lines = normalized.split('\n');
    if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();
    final rows = lines.map((r) => r.split('\t')).toList();
    return DocumentTable.checked(
        rows, List.filled(rows.first.length, 'default'));
  }

  // Prevent spreadsheet formula injection when the user pastes the data.
  static String spreadsheetText(DocumentTable t) => t.rows
      .map((row) => row.map((v) {
            if (v.contains('\t')) {
              throw const FormatException(
                  'لا يمكن نقل خلية تتضمن علامة تبويب.');
            }
            return RegExp(r'^\s*[=+\-@]').hasMatch(v) ? "'$v" : v;
          }).join('\t'))
      .join('\n');
}
