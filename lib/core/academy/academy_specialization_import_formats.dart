import 'dart:convert';
import 'dart:typed_data';

import 'academy_csv_import.dart';
import 'academy_xlsx_reader.dart';

/// Converts external files into the existing validated, draft-only import
/// envelope. The caller must preview and separately confirm a CAS commit.
class AcademySpecializationImportFormats {
  static const maxRows = 1000;
  static const maxTextBytes = 4 * 1024 * 1024;
  static const supportedColumns = <String>{
    'id',
    'title',
    'parentId',
    'description',
    'specializationCode',
    'academicOwner',
    'specializationColor',
    'specializationReviewAt',
    'specializationOutcomes',
    'specializationKeywords',
  };

  static String normalize(String filename, Uint8List bytes) {
    final lower = filename.toLowerCase();
    if (bytes.length > maxTextBytes) {
      throw const FormatException('تجاوز حجم الملف 4 ميجابايت');
    }
    if (lower.endsWith('.json')) {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map ||
          decoded['format'] != 'shca-specializations-v1' ||
          decoded['specializations'] is! List) {
        throw const FormatException('صيغة JSON غير متوافقة');
      }
      return jsonEncode(decoded);
    }
    final rows = lower.endsWith('.csv')
        ? AcademyCsvImport.parseCsv(utf8.decode(bytes))
        : lower.endsWith('.xlsx')
            ? AcademyXlsxReader.readFirstSheet(bytes)
            : throw const FormatException('الصيغ المتاحة: JSON وCSV وXLSX');
    if (rows.isEmpty) throw const FormatException('لا توجد صفوف في الملف');
    if (rows.length - 1 > maxRows) {
      throw const FormatException('تجاوز 1000 تخصص');
    }
    final header = rows.first.map((v) => v.trim()).toList();
    final known = <String>{};
    for (final column in header) {
      if (!supportedColumns.contains(column)) {
        throw FormatException('عمود غير مدعوم: $column');
      }
      if (!known.add(column)) throw FormatException('عمود مكرر: $column');
    }
    if (!known.containsAll({'id', 'title', 'parentId'})) {
      throw const FormatException('الأعمدة الإلزامية: id وtitle وparentId');
    }
    final result = <Map<String, dynamic>>[];
    for (var line = 1; line < rows.length; line++) {
      final data = rows[line];
      if (data.length > header.length &&
          data.skip(header.length).any((v) => v.trim().isNotEmpty)) {
        throw FormatException('السطر ${line + 1}: خلايا خارج الأعمدة المعرّفة');
      }
      final record = <String, dynamic>{};
      for (var c = 0; c < header.length; c++) {
        final value = c < data.length ? data[c].trim() : '';
        if (value.isEmpty) continue;
        final key = header[c];
        record[key] =
            key == 'specializationOutcomes' || key == 'specializationKeywords'
                ? value
                    .split('|')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList()
                : value;
      }
      result.add(record);
    }
    return jsonEncode(
        {'format': 'shca-specializations-v1', 'specializations': result});
  }
}
