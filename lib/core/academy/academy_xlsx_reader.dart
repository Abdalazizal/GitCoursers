import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Reads the first worksheet of an .xlsx file into rows of text. Only the
/// sheet values and shared strings are read; formulas are not evaluated.
class AcademyXlsxReader {
  static const maxBytes = 4 * 1024 * 1024;
  static const maxExpandedBytes = 16 * 1024 * 1024;
  static const maxEntries = 100;
  static const maxSheets = 16;

  static List<List<String>> readFirstSheet(Uint8List bytes) =>
      readSheet(bytes, 1);

  /// Bounded, individually selectable sheet IDs. Spreadsheet formulas,
  /// external links, macros and embedded files are never evaluated or accepted.
  static List<int> sheetNumbers(Uint8List bytes) {
    final files = _checkedFiles(bytes);
    return _numbers(files);
  }

  static List<List<String>> readSheet(Uint8List bytes, int sheetNumber) {
    final files = _checkedFiles(bytes);
    if (!_numbers(files).contains(sheetNumber)) {
      throw const FormatException('ورقة Excel المطلوبة غير موجودة');
    }
    final sheet = files['xl/worksheets/sheet$sheetNumber.xml'];
    if (sheet == null) {
      throw const FormatException('ورقة Excel المطلوبة غير موجودة');
    }
    final shared = _sharedStrings(files['xl/sharedStrings.xml']);
    final rows = _rows(_xml(sheet), shared);
    return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
  }

  static List<int> _numbers(Map<String, ArchiveFile> files) {
    final numbers = <int>[];
    final pattern = RegExp(r'^xl/worksheets/sheet([0-9]+)\.xml$');
    for (final name in files.keys) {
      final match = pattern.firstMatch(name);
      if (match != null) {
        final number = int.tryParse(match.group(1)!);
        if (number != null && number > 0 && number <= 999) numbers.add(number);
      }
    }
    numbers.sort();
    if (numbers.length > maxSheets) {
      throw const FormatException('عدد أوراق Excel يتجاوز الحد المسموح');
    }
    return numbers;
  }

  static Map<String, ArchiveFile> _checkedFiles(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('حجم ملف Excel غير مسموح');
    }
    final archive = _decode(bytes);
    if (archive.files.length > maxEntries) {
      throw const FormatException('ملف Excel يحتوي مرفقات كثيرة');
    }
    final out = <String, ArchiveFile>{};
    var size = 0;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.toLowerCase();
      if (file.name.startsWith('/') ||
          file.name.contains('\\') ||
          file.name.split('/').contains('..') ||
          out.containsKey(file.name) ||
          name.contains('vbaproject') ||
          name.contains('externallinks') ||
          name.contains('activex') ||
          name.contains('embeddings') ||
          name.contains('connections.xml') ||
          name.contains('querytables') ||
          name.contains('oleobjects')) {
        throw const FormatException('ملف Excel يتضمن مكونات غير آمنة');
      }
      size += file.size;
      if (file.size > 8 * 1024 * 1024 || size > maxExpandedBytes) {
        throw const FormatException('ملف Excel موسع يتجاوز حد السلامة');
      }
      out[file.name] = file;
      if (file.name.endsWith('.xml') || file.name.endsWith('.rels')) {
        final xml = _xml(file);
        if (RegExp(
                r'<!DOCTYPE|<!ENTITY|<f(?:\s|>|/)|TargetMode\s*=\s*["\x27]External',
                caseSensitive: false)
            .hasMatch(xml)) {
          throw const FormatException(
              'ملف Excel يحتوي صيغًا أو مراجع خارجية مرفوضة');
        }
      }
    }
    return out;
  }

  static Archive _decode(Uint8List bytes) {
    try {
      return ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('الملف ليس مصنف Excel صالحاً');
    }
  }

  static String _xml(ArchiveFile file) =>
      utf8.decode(file.content as List<int>);

  static List<String> _sharedStrings(ArchiveFile? file) {
    if (file == null) return const [];
    final items = RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true);
    final matches = items.allMatches(_xml(file)).toList();
    if (matches.length > 10000) {
      throw const FormatException('جدول سلاسل Excel كبير جداً');
    }
    return [for (final m in matches) _textRuns(m.group(1)!)];
  }

  /// Concatenates every `<t>` run inside an element, unescaping XML entities.
  static String _textRuns(String body) {
    final runs = RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true);
    return runs.allMatches(body).map((m) => _unescape(m.group(1)!)).join();
  }

  static List<List<String>> _rows(String xml, List<String> shared) {
    final rowRe = RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true);
    final cellRe = RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true);
    final refRe = RegExp(r'\br="([A-Z]+)\d+"');
    final typeRe = RegExp(r'\bt="([^"]+)"');
    final out = <List<String>>[];
    var count = 0;
    for (final row in rowRe.allMatches(xml)) {
      if (++count > 2001) {
        throw const FormatException('عدد صفوف Excel يتجاوز الحد');
      }
      final cells = <int, String>{};
      var last = -1;
      for (final cell in cellRe.allMatches(row.group(1)!)) {
        final attrs = cell.group(1)!;
        final ref = refRe.firstMatch(attrs)?.group(1);
        final col = ref == null ? last + 1 : _columnIndex(ref);
        if (col > 100 || col < 0) {
          throw const FormatException('عدد أعمدة Excel غير مقبول');
        }
        final type = typeRe.firstMatch(attrs)?.group(1);
        cells[col] = _cellValue(cell.group(2) ?? '', type, shared);
        if (col > last) last = col;
      }
      out.add([for (var c = 0; c <= last; c++) cells[c] ?? '']);
    }
    return out;
  }

  static String _cellValue(String body, String? type, List<String> shared) {
    if (type == 'inlineStr') return _textRuns(body);
    final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
    if (v == null) return '';
    if (type == 's') {
      final index = int.tryParse(v);
      if (index == null || index < 0 || index >= shared.length) {
        throw const FormatException('مرجع نص Excel غير صالح');
      }
      return shared[index];
    }
    return _unescape(v);
  }

  /// A=0, B=1, ..., Z=25, AA=26.
  static int _columnIndex(String letters) {
    var value = 0;
    for (final unit in letters.codeUnits) {
      value = value * 26 + (unit - 64);
    }
    return value - 1;
  }

  static String _unescape(String text) => text
      .replaceAllMapped(RegExp(r'&#x([0-9A-Fa-f]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAllMapped(RegExp(r'&#([0-9]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)))
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}
