import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/book_file_importer.dart';

void main() {
  test('imports UTF-8 Arabic text', () {
    final result = BookFileImporter.extract(
        'lesson.txt', Uint8List.fromList(utf8.encode('الفصل الأول\nمقدمة')));
    expect(result.text, contains('الفصل الأول'));
  });
  test('rejects unsupported files', () {
    expect(() => BookFileImporter.extract('a.exe', Uint8List.fromList([1])),
        throwsFormatException);
  });
}
