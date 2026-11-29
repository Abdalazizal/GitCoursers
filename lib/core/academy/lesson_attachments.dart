import 'dart:convert';
import 'dart:typed_data';

/// An intentionally bounded, offline attachment store for published lessons.
/// No user-supplied code is executed, and these are not shared with other
/// accounts or uploaded to a server. A local backup can include the bytes.
class LessonAttachments {
  const LessonAttachments._();
  static const key = 'academy_lesson_attachments_v1';
  static const maxSingleBytes = 2 * 1024 * 1024;
  static const maxTotalBytes = 20 * 1024 * 1024;
  static const maxRecords = 100;
  static const supportedExtensions = <String>{
    'pdf',
    'txt',
    'md',
    'png',
    'jpg',
    'jpeg',
  };

  static String safeName(String value) {
    final name = value.replaceAll('\\', '/').split('/').last.trim();
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.length > 120 ||
        name.contains(RegExp(r'[\x00-\x1f]'))) {
      throw const FormatException('اسم المرفق غير صالح');
    }
    return name;
  }

  static String extension(String name) {
    final lastDot = name.lastIndexOf('.');
    final ext = lastDot < 0 ? '' : name.substring(lastDot + 1).toLowerCase();
    if (!supportedExtensions.contains(ext)) {
      throw const FormatException('نوع المرفق غير مدعوم');
    }
    return ext;
  }

  static bool matchingContent(String ext, Uint8List bytes) {
    if (bytes.isEmpty) return false;
    if (ext == 'pdf') {
      return bytes.length >= 5 && utf8.decode(bytes.sublist(0, 5)) == '%PDF-';
    }
    if (ext == 'png') {
      const signature = [137, 80, 78, 71, 13, 10, 26, 10];
      return bytes.length >= signature.length &&
          List.generate(signature.length, (i) => bytes[i] == signature[i])
              .every((value) => value);
    }
    if (ext == 'jpg' || ext == 'jpeg') {
      return bytes.length >= 3 &&
          bytes[0] == 0xff &&
          bytes[1] == 0xd8 &&
          bytes[2] == 0xff;
    }
    try {
      final text = utf8.decode(bytes, allowMalformed: false);
      return !text.contains('\u0000');
    } catch (_) {
      return false;
    }
  }

  static Map<String, dynamic> create({
    required String id,
    required Map<String, dynamic> lesson,
    required String fileName,
    required Uint8List data,
    DateTime? now,
  }) {
    if (lesson['type'] != 'lesson' ||
        lesson['status'] != 'published' ||
        lesson['archived'] == true) {
      throw StateError('لا يمكن إضافة مرفق إلا لدرس منشور ومتواجد');
    }
    final name = safeName(fileName);
    final ext = extension(name);
    if (data.isEmpty ||
        data.length > maxSingleBytes ||
        !matchingContent(ext, data)) {
      throw const FormatException(
          'المرفق تالف أو أكبر من 2 ميجابايت أو امتداده لا يطابق محتواه');
    }
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    final record = <String, dynamic>{
      'id': id,
      'lessonId': lesson['id'].toString(),
      'fileName': name,
      'extension': ext,
      'encoded': base64Encode(data),
      'bytes': data.length,
      'sourceVersion': lesson['updatedAt'],
      'archived': false,
      'createdAt': at,
      'updatedAt': at,
    };
    final issues = validate([record]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return record;
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.length > maxRecords) {
      return ['عدد المرفقات أكبر من الحد المسموح'];
    }
    final ids = <String>{};
    var total = 0;
    final errors = <String>[];
    for (final row in records) {
      final id = row['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        errors.add('معرف مرفق ناقص أو مكرر');
        continue;
      }
      if (row['lessonId'] is! String ||
          (row['lessonId'] as String).trim().isEmpty ||
          row['archived'] is! bool ||
          DateTime.tryParse(row['createdAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['sourceVersion']?.toString() ?? '') == null) {
        errors.add('بيانات مرجع أو تاريخ المرفق غير صالحة: $id');
        continue;
      }
      try {
        final name = safeName(row['fileName'] as String);
        final ext = extension(name);
        if (row['extension'] != ext) {
          throw const FormatException('امتداد غير متطابق');
        }
        final b64 = row['encoded'];
        final length = row['bytes'];
        if (b64 is! String ||
            b64.length > ((maxSingleBytes + 2) ~/ 3) * 4 ||
            length is! int ||
            length < 1 ||
            length > maxSingleBytes) {
          throw const FormatException('حجم المرفق غير صالح');
        }
        final data = base64Decode(b64);
        if (data.length != length ||
            !matchingContent(ext, Uint8List.fromList(data))) {
          throw const FormatException('محتوى المرفق غير متطابق');
        }
        total += length;
      } catch (_) {
        errors.add('محتوى مرفق غير صالح: $id');
      }
    }
    if (total > maxTotalBytes) {
      errors.add('سعة المرفقات المحلية تجاوزت 20 ميجابايت');
    }
    return errors;
  }

  /// One lesson's attachments in the requested archive state. Live attachments by default.
  static List<Map<String, dynamic>> forLesson(
          List<Map<String, dynamic>> records, String lessonId,
          {bool archived = false}) =>
      [
        for (final r in records)
          if (r['lessonId'] == lessonId && (r['archived'] == true) == archived)
            r
      ];

  static Uint8List contents(Map<String, dynamic> row) {
    final errors = validate([row]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return base64Decode(row['encoded'] as String);
  }
}
