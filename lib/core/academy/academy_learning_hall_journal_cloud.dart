import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Strict client data contract. These are private, voluntary checkpoints;
/// server enrollment verification does NOT establish that media was watched.
class AcademyLearningHallJournalCloud {
  const AcademyLearningHallJournalCloud._();
  static const scope = 'private_student_notes_not_official_evidence';
  static const kinds = <String>['reading', 'video', 'audio', 'pdf'];

  static String sourceHash(String lessonId, String kind) {
    if (lessonId.isEmpty || lessonId.length > 120 || !kinds.contains(kind)) {
      throw const FormatException('مرجع الدرس أو نوع الوسيط غير صالح');
    }
    // Stable lesson-level personal checkpoint; NOT a proof of a remote file.
    return sha256
        .convert(utf8.encode('learning-hall-personal|$lessonId|$kind'))
        .toString();
  }

  static Map<String, dynamic>? parse(Object? value,
      {required String kind, required String source}) {
    if (value is! Map || !kinds.contains(kind)) return null;
    final data = Map<String, dynamic>.from(value);
    final revision = data['revision'];
    if (data['scope'] != scope ||
        revision is! int ||
        revision < 0 ||
        revision > 100000 ||
        data['sourceChanged'] is! bool) {
      return null;
    }
    final raw = data['item'];
    if (raw == null) return data;
    if (revision == 0 || raw is! Map) return null;
    final item = Map<String, dynamic>.from(raw);
    if (item['mediaKind'] != kind ||
        item['sourceHash'] != source ||
        item['note'] is! String ||
        (item['note'] as String).length > 1500 ||
        item['positionMs'] is! int ||
        (item['positionMs'] as int) < 0 ||
        (item['positionMs'] as int) > 86400000 ||
        item['durationMs'] is! int ||
        (item['durationMs'] as int) < 0 ||
        (item['durationMs'] as int) > 86400000 ||
        (item['durationMs'] != 0 && item['positionMs'] > item['durationMs']) ||
        item['page'] is! int ||
        (item['page'] as int) < 0 ||
        (item['page'] as int) > 50000 ||
        (kind != 'pdf' && item['page'] != 0) ||
        (kind == 'pdf' && item['positionMs'] != 0) ||
        item['anchors'] is! List ||
        (item['anchors'] as List).length > 24 ||
        item['updatedAt'] is! String ||
        DateTime.tryParse(item['updatedAt'] as String) == null) {
      return null;
    }
    final seen = <String>{};
    for (final anchor in item['anchors'] as List) {
      if (anchor is! Map ||
          anchor['at'] is! int ||
          (anchor['at'] as int) < 0 ||
          (anchor['at'] as int) > 86400000 ||
          anchor['label'] is! String ||
          (anchor['label'] as String).trim().isEmpty ||
          (anchor['label'] as String).length > 100 ||
          !seen.add('${anchor['at']}|${anchor['label']}')) {
        return null;
      }
    }
    return data;
  }
}
