/// Device-local playback journal for saved lecture projects.
///
/// It never represents institutional attendance, course completion, or a
/// trustworthy remote audit. Only sampled *playing* intervals are counted.
class MediaViewingHistory {
  const MediaViewingHistory._();

  static const key = 'academy_media_viewing_history_v1';
  static const maxRecords = 1500;
  static const maxIncrementMs = 120000;

  static String identity(String projectId, String sourceName, int sourceBytes) {
    if (projectId.trim().isEmpty ||
        projectId.length > 100 ||
        sourceName.trim().isEmpty ||
        sourceName.length > 250 ||
        sourceBytes <= 0) {
      throw const FormatException('بيانات مصدر التشغيل غير صالحة');
    }
    // Stable FNV-1a over project and file metadata; the original fields are
    // also stored and checked on every update, making collisions fail closed.
    var hash = 0x811c9dc5;
    for (final code
        in '$projectId\u0000$sourceName\u0000$sourceBytes'.codeUnits) {
      hash = ((hash ^ code) * 0x01000193) & 0xffffffff;
    }
    return 'view_${projectId}_${hash.toRadixString(16)}';
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    final errors = <String>[];
    if (records.length > maxRecords) {
      errors.add('عدد سجلات المشاهدة أكبر من الحد المحلي');
    }
    final ids = <String>{};
    for (final row in records) {
      final id = row['id'];
      final projectId = row['projectId'];
      final name = row['sourceName'];
      final bytes = row['sourceBytes'];
      final position = row['positionMs'];
      final duration = row['durationMs'];
      final watched = row['watchedMs'];
      if (id is! String ||
          !ids.add(id) ||
          projectId is! String ||
          name is! String ||
          bytes is! int ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 180 ||
          position is! int ||
          duration is! int ||
          watched is! int ||
          position < 0 ||
          duration <= 0 ||
          position > duration ||
          watched < 0 ||
          watched > 3600000000 || // up to 1000h of replays
          row['archived'] is! bool ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null) {
        errors.add('سجل مشاهدة غير صالح');
        continue;
      }
      try {
        if (identity(projectId, name, bytes) != id) {
          errors.add('هوية مصدر المشاهدة لا تطابق السجل');
        }
      } catch (_) {
        errors.add('بيانات مصدر المشاهدة غير صالحة');
      }
    }
    return errors;
  }

  /// Rows in the requested archive state whose title or source name contains the query.
  /// The query is trimmed and compared in lower case; an empty query matches every row.
  static List<Map<String, dynamic>> filterRows(List<Map<String, dynamic>> rows,
      {required bool archived, String query = ''}) {
    final needle = query.trim().toLowerCase();
    return [
      for (final row in rows)
        if ((row['archived'] == true) == archived &&
            '${row['title']} ${row['sourceName']}'
                .toLowerCase()
                .contains(needle))
          row,
    ];
  }

  /// Watched time of the live (not archived) rows only.
  static int liveWatchedMs(List<Map<String, dynamic>> rows) => [
        for (final row in rows)
          if (row['archived'] != true) (row['watchedMs'] as int),
      ].fold<int>(0, (sum, ms) => sum + ms);

  /// Arabic h/m/s label; hours appear only from one hour up.
  static String formatDuration(int ms) {
    final seconds = ms ~/ 1000;
    final hours = seconds ~/ 3600;
    return '${hours > 0 ? '$hours س ' : ''}${(seconds % 3600) ~/ 60} د ${seconds % 60} ث';
  }

  /// Count wall-clock playback time, not the distance jumped by seek/scrub.
  /// An implausible discontinuity or buffering yields zero credit.
  static int eligibleWatchedMs({
    required int beforePositionMs,
    required int afterPositionMs,
    required int elapsedMs,
    required double speed,
    required bool continuouslyPlaying,
  }) {
    if (!continuouslyPlaying ||
        elapsedMs <= 0 ||
        elapsedMs > 10000 ||
        speed < 0.5 ||
        speed > 2 ||
        !speed.isFinite) {
      return 0;
    }
    final movement = afterPositionMs - beforePositionMs;
    if (movement <= 0 || movement > elapsedMs * speed + 400) return 0;
    return (movement / speed).round().clamp(0, elapsedMs).toInt();
  }

  /// Where a learner resumes a file. Starts at 0 when there is no usable record,
  /// the record is archived, the identity is invalid or duplicated, the saved
  /// position is under 5 seconds, or it is within the last 10 seconds (finished).
  static int resumePositionMs(
    List<Map<String, dynamic>> records, {
    required String projectId,
    required String sourceName,
    required int sourceBytes,
  }) {
    String? id;
    try {
      id = identity(projectId, sourceName, sourceBytes);
    } on FormatException {
      return 0;
    }
    final matches = records.where((r) => r['id'] == id).toList();
    if (matches.length != 1) return 0;
    final row = matches.first;
    if (row['archived'] == true) return 0;
    final position = row['positionMs'];
    final duration = row['durationMs'];
    if (position is! int || duration is! int || duration <= 0) return 0;
    if (position < 5000 || position >= duration - 10000) return 0;
    return position;
  }

  static List<Map<String, dynamic>> record(
    List<Map<String, dynamic>> existing, {
    required String projectId,
    required String title,
    required String sourceName,
    required int sourceBytes,
    required int positionMs,
    required int durationMs,
    required int watchedDeltaMs,
    DateTime? now,
  }) {
    final problems = validate(existing);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    final id = identity(projectId, sourceName, sourceBytes);
    if (watchedDeltaMs < 0 ||
        watchedDeltaMs > maxIncrementMs ||
        durationMs <= 0 ||
        positionMs < 0 ||
        positionMs > durationMs ||
        title.trim().isEmpty ||
        title.length > 180) {
      throw const FormatException('قياسات المشاهدة غير صالحة');
    }
    final matches = existing.where((r) => r['id'] == id).toList();
    if (matches.length > 1) throw StateError('هوية مشاهدة مكررة');
    final before = matches.firstOrNull;
    if (before != null &&
        (before['projectId'] != projectId ||
            before['sourceName'] != sourceName ||
            before['sourceBytes'] != sourceBytes)) {
      throw StateError('تعارض هوية ملف الوسائط؛ لم نستبدل سجلاً قديماً');
    }
    final next = <String, dynamic>{
      'id': id,
      'projectId': projectId,
      'title': title.trim(),
      'sourceName': sourceName,
      'sourceBytes': sourceBytes,
      'positionMs': positionMs,
      'durationMs': durationMs,
      'watchedMs': (before?['watchedMs'] as int? ?? 0) + watchedDeltaMs,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'archived': before?['archived'] == true,
    };
    final updated = <Map<String, dynamic>>[
      for (final r in existing)
        if (r['id'] != id) Map<String, dynamic>.from(r),
      next,
    ];
    final afterProblems = validate(updated);
    if (afterProblems.isNotEmpty) throw FormatException(afterProblems.first);
    return updated;
  }

  static List<Map<String, dynamic>> setArchived(
      List<Map<String, dynamic>> existing, String id, bool archived) {
    final problems = validate(existing);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    if (!existing.any((r) => r['id'] == id)) {
      throw StateError('السجل لم يعد موجودًا');
    }
    final updated = [
      for (final row in existing)
        if (row['id'] == id)
          {...row, 'archived': archived}
        else
          Map<String, dynamic>.from(row)
    ];
    return updated;
  }

  static List<Map<String, dynamic>> remove(
      List<Map<String, dynamic>> existing, String id) {
    final problems = validate(existing);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    if (!existing.any((row) => row['id'] == id)) {
      throw StateError('السجل لم يعد موجودًا');
    }
    return existing
        .where((row) => row['id'] != id)
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }
}
