import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Pure validation for governed, institution-bound cloud lesson attachments.
/// Never persist or expose bearer download URLs in the lesson catalog.
class AcademyLessonAssetsCloud {
  static const maxBytes = 8 * 1024 * 1024;
  static final _id = RegExp(r'^a_[A-Za-z0-9_-]{22}$');
  static final _lesson = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  static final _institution = RegExp(r'^[A-Za-z0-9_-]{3,80}$');
  static final _hash = RegExp(r'^[a-f0-9]{64}$');
  static final _name = RegExp(r'^[^\x00-\x1f\\/]+\.[A-Za-z0-9]{2,5}$');

  static const extensions = <String, String>{
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'mp3': 'audio/mpeg',
    'mp4': 'video/mp4',
  };

  static String newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return 'a_${base64UrlEncode(bytes).replaceAll('=', '')}';
  }

  static String? detect(Uint8List bytes) {
    if (bytes.length < 12 || bytes.length > maxBytes) return null;
    bool at(int offset, List<int> signature) =>
        offset >= 0 &&
        bytes.length >= offset + signature.length &&
        List.generate(
                signature.length, (i) => bytes[offset + i] == signature[i])
            .every((equal) => equal);
    if (at(0, [37, 80, 68, 70, 45]) &&
        latin1
            .decode(
                bytes.sublist(bytes.length > 1024 ? bytes.length - 1024 : 0))
            .contains('%%EOF')) {
      return 'application/pdf';
    }
    if (at(0, [137, 80, 78, 71, 13, 10, 26, 10]) && at(12, [73, 72, 68, 82])) {
      return 'image/png';
    }
    if (at(0, [255, 216, 255]) && at(bytes.length - 2, [255, 217])) {
      return 'image/jpeg';
    }
    if (at(0, [73, 68, 51]) || (bytes[0] == 255 && (bytes[1] & 224) == 224)) {
      return 'audio/mpeg';
    }
    if (at(4, [102, 116, 121, 112])) return 'video/mp4';
    return null;
  }

  static String? mimeFor(String filename, Uint8List bytes) {
    if (filename.length > 100 ||
        filename.trim() != filename ||
        filename.contains('..') ||
        !_name.hasMatch(filename)) {
      return null;
    }
    final mime = extensions[filename.split('.').last.toLowerCase()];
    return mime != null && detect(bytes) == mime ? mime : null;
  }

  static Future<String> digest(Uint8List bytes) async {
    final hash = await Sha256().hash(bytes);
    return hash.bytes
        .map((part) => part.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static String storagePath(
      String institutionId, String lessonId, String assetId) {
    if (!_institution.hasMatch(institutionId) ||
        !_lesson.hasMatch(lessonId) ||
        !_id.hasMatch(assetId)) {
      throw const FormatException('معرف المرفق غير صالح');
    }
    return 'academy_lesson_assets/$institutionId/$lessonId/$assetId';
  }

  static Map<String, dynamic>? readable(String id, Map<String, dynamic>? data,
      {required String institutionId,
      required String lessonId,
      required bool staff}) {
    if (!_id.hasMatch(id) ||
        data == null ||
        data['recordId'] != id ||
        data['institutionId'] != institutionId ||
        data['lessonId'] != lessonId ||
        data['filename'] is! String ||
        data['mimeType'] is! String ||
        data['sizeBytes'] is! int ||
        data['sha256'] is! String ||
        !_hash.hasMatch(data['sha256'] as String)) {
      return null;
    }
    final filename = data['filename'] as String;
    final mime = extensions[filename.split('.').last.toLowerCase()];
    if (!_name.hasMatch(filename) ||
        filename.length > 100 ||
        filename.contains('..') ||
        mime != data['mimeType'] ||
        (data['sizeBytes'] as int) < 12 ||
        (data['sizeBytes'] as int) > maxBytes ||
        !const {'reserved', 'submitted', 'published', 'rejected', 'revoked'}
            .contains(data['status'])) {
      return null;
    }
    if (!staff && data['status'] != 'published') return null;
    return {...data, 'assetId': id};
  }
}
