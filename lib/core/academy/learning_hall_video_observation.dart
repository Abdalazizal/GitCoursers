import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'media_viewing_history.dart';

/// Private, device-local observations of direct HTTPS lesson video playback.
///
/// A seek does not grant viewing time; playback records NEVER become attendance,
/// enrollment, official completion, a passing grade or a competency certificate.
class LearningHallVideoObservation {
  const LearningHallVideoObservation._();
  static const key = 'academy_lesson_video_observations_v661';
  static const maxRecords = 300;
  static const maxBookmarks = 40;
  static const maxWatchedMs = 3600000000;

  static String fingerprint(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        url.length > 4096) {
      throw const FormatException('يجب اختيار رابط فيديو HTTPS آمن');
    }
    // Store only a hash, never an expiring/signed URL or its secret query token.
    return sha256.convert(utf8.encode(url)).toString();
  }

  static String id(String lessonId, String url) {
    if (lessonId.trim().isEmpty || lessonId.length > 120) {
      throw const FormatException('معرف الدرس غير صالح');
    }
    return 'lesson_video_${sha256.convert(utf8.encode('$lessonId|${fingerprint(url)}'))}';
  }

  static Map<String, dynamic> initial({
    required String lessonId,
    required String title,
    required String url,
    required String sourceVersion,
    DateTime? now,
  }) {
    if (title.trim().isEmpty ||
        title.length > 180 ||
        DateTime.tryParse(sourceVersion) == null) {
      throw const FormatException('بيانات درس الفيديو غير صالحة');
    }
    return {
      'id': id(lessonId, url),
      'lessonId': lessonId,
      'title': title.trim(),
      'fingerprint': fingerprint(url),
      'sourceVersion': sourceVersion,
      'positionMs': 0,
      'durationMs': 0,
      'watchedMs': 0,
      'bookmarks': <Map<String, dynamic>>[],
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  static int observation({
    required int beforeMs,
    required int afterMs,
    required int elapsedMs,
    required double speed,
    required bool continuous,
  }) =>
      MediaViewingHistory.eligibleWatchedMs(
          beforePositionMs: beforeMs,
          afterPositionMs: afterMs,
          elapsedMs: elapsedMs,
          speed: speed,
          continuouslyPlaying: continuous);

  static int resumeMs(Map<String, dynamic> row, int actualDurationMs) {
    if (validate([row]).isNotEmpty || actualDurationMs <= 0) return 0;
    final pos = row['positionMs'] as int;
    if (pos < 5000 || pos >= actualDurationMs - 15000) return 0;
    return pos.clamp(0, actualDurationMs);
  }

  static List<Map<String, dynamic>> record({
    required List<Map<String, dynamic>> current,
    required Map<String, dynamic> identity,
    required int positionMs,
    required int durationMs,
    required int watchedIncrementMs,
    DateTime? now,
  }) {
    final oldErrors = validate(current);
    if (oldErrors.isNotEmpty) throw FormatException(oldErrors.first);
    if (durationMs < 1 ||
        durationMs > 86400000 ||
        positionMs < 0 ||
        positionMs > durationMs ||
        watchedIncrementMs < 0 ||
        watchedIncrementMs > 120000) {
      throw const FormatException('موضع المشاهدة أو المدة غير صالح');
    }
    if (validate([identity]).isNotEmpty) {
      throw const FormatException('هوية الفيديو غير صالحة');
    }
    final old = current.where((r) => r['id'] == identity['id']).firstOrNull;
    if (old == null && current.length >= maxRecords) {
      throw const FormatException('مكتبة المشاهدة وصلت إلى حدها المحلي');
    }
    if (old != null &&
        (old['lessonId'] != identity['lessonId'] ||
            old['fingerprint'] != identity['fingerprint'] ||
            old['sourceVersion'] != identity['sourceVersion'])) {
      throw StateError('مرجع الفيديو تغير؛ لا يمكن دمج مشاهدات مصدر مختلف');
    }
    final watched = (old?['watchedMs'] as int? ?? 0) + watchedIncrementMs;
    if (watched > maxWatchedMs) {
      throw const FormatException('سجل مشاهدة تجاوز الحد');
    }
    final next = <String, dynamic>{
      ...identity,
      'positionMs': positionMs,
      'durationMs': durationMs,
      'watchedMs': watched,
      'bookmarks': old?['bookmarks'] ?? identity['bookmarks'],
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    };
    final output = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] != identity['id']) row,
      next,
    ];
    final issues = validate(output);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return output;
  }

  static List<Map<String, dynamic>> bookmark({
    required List<Map<String, dynamic>> current,
    required String recordId,
    required int positionMs,
    required String label,
    DateTime? now,
  }) {
    final errors = validate(current);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final old = current.where((row) => row['id'] == recordId).firstOrNull;
    if (old == null) throw StateError('لا يوجد سجل مشاهدة لحفظ العلامة');
    final marks = (old['bookmarks'] as List).cast<Map<String, dynamic>>();
    if (marks.length >= maxBookmarks ||
        label.trim().isEmpty ||
        label.trim().length > 120 ||
        positionMs < 0 ||
        positionMs > (old['durationMs'] as int)) {
      throw const FormatException('علامة زمنية غير صالحة');
    }
    final nextMarks = <Map<String, dynamic>>[
      ...marks,
      {
        'atMs': positionMs,
        'label': label.trim(),
        'createdAt': (now ?? DateTime.now()).toUtc().toIso8601String()
      },
    ]..sort((a, b) => (a['atMs'] as int).compareTo(b['atMs'] as int));
    final output = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] == recordId)
          <String, dynamic>{
            ...row,
            'bookmarks': nextMarks,
            'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
          }
        else
          row,
    ];
    final issues = validate(output);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return output;
  }

  /// Deletion only affects the learner's private device journal.
  static List<Map<String, dynamic>> remove(
      List<Map<String, dynamic>> records, String recordId) {
    final errors = validate(records);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    if (!records.any((r) => r['id'] == recordId)) {
      throw StateError('السجل لم يعد موجودًا');
    }
    return [
      for (final row in records)
        if (row['id'] != recordId) Map<String, dynamic>.from(row)
    ];
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    final issues = <String>[], ids = <String>{};
    if (records.length > maxRecords) {
      issues.add('عدد المشاهدات أكبر من الحد المحلي');
    }
    for (final row in records) {
      final id = row['id'],
          lessonId = row['lessonId'],
          fingerprint = row['fingerprint'];
      final duration = row['durationMs'],
          position = row['positionMs'],
          watched = row['watchedMs'];
      if (id is! String ||
          !RegExp(r'^lesson_video_[a-f0-9]{64}$').hasMatch(id) ||
          !ids.add(id) ||
          lessonId is! String ||
          lessonId.isEmpty ||
          lessonId.length > 120 ||
          fingerprint is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 180 ||
          DateTime.tryParse(row['sourceVersion']?.toString() ?? '') == null ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null ||
          position is! int ||
          duration is! int ||
          watched is! int ||
          position < 0 ||
          duration < 0 ||
          duration > 86400000 ||
          (duration > 0 && position > duration) ||
          (duration == 0 && position != 0) ||
          watched < 0 ||
          watched > maxWatchedMs) {
        issues.add('سجل مشاهدة فيديو غير صالح');
        continue;
      }
      final expectedId =
          'lesson_video_${sha256.convert(utf8.encode('$lessonId|$fingerprint'))}';
      if (id != expectedId) {
        issues.add('بصمة مرجع الفيديو لا تطابق معرف الدرس');
        continue;
      }
      final marks = row['bookmarks'];
      if (marks is! List || marks.length > maxBookmarks) {
        issues.add('علامات فيديو غير صالحة');
        continue;
      }
      for (final mark in marks) {
        if (mark is! Map ||
            mark['atMs'] is! int ||
            mark['atMs'] < 0 ||
            mark['atMs'] > duration ||
            mark['label'] is! String ||
            (mark['label'] as String).trim().isEmpty ||
            (mark['label'] as String).length > 120 ||
            DateTime.tryParse(mark['createdAt']?.toString() ?? '') == null) {
          issues.add('علامة زمنية غير صالحة');
          break;
        }
      }
    }
    return issues;
  }
}
