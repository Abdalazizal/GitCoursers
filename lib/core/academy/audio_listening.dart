/// Rules for listening to lesson audio: lifecycle, supported formats, saved
/// position, speed presets and bookmarks. Pure functions, so the rules can be
/// tested without a device. Playback itself lives in the screen.
class AudioListening {
  static const storageKey = 'audio_listening_v1';
  static const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
  static const maxBookmarks = 50;
  static const maxLabel = 80;
  static const maxRecords = 500;
  static const extensions = {'mp3', 'm4a', 'wav', 'ogg'};

  static const states = [
    'unloaded',
    'ready',
    'playing',
    'paused',
    'completed',
    'failed'
  ];
  static const transitions = <String, Set<String>>{
    'unloaded': {'ready', 'failed'},
    'ready': {'playing', 'failed', 'unloaded'},
    'playing': {'paused', 'completed', 'failed', 'unloaded'},
    'paused': {'playing', 'completed', 'failed', 'unloaded'},
    'completed': {'playing', 'unloaded'},
    'failed': {'unloaded'},
  };
  static const stateLabels = {
    'unloaded': 'غير محمّل',
    'ready': 'جاهز',
    'playing': 'جارٍ الاستماع',
    'paused': 'متوقف',
    'completed': 'مكتمل',
    'failed': 'فشل الملف',
  };

  /// Returns [to] when the move is allowed; throws a readable error otherwise.
  static String change(String from, String to) {
    if (!states.contains(to)) {
      throw const FormatException('حالة التشغيل غير معروفة');
    }
    if (!(transitions[from] ?? const <String>{}).contains(to)) {
      throw StateError(
          'انتقال غير مسموح: ${stateLabels[from] ?? from} ← ${stateLabels[to]}');
    }
    return to;
  }

  static String _ext(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  }

  /// Null when the file can be played; otherwise the reason to show the learner.
  static String? unsupportedMessage(String fileName) {
    if (extensions.contains(_ext(fileName))) return null;
    return 'الترميز غير مدعوم لهذا الملف؛ استخدم mp3 أو m4a أو wav أو ogg.';
  }

  static int clampPosition(int positionMs, int durationMs) {
    if (positionMs < 0) return 0;
    if (durationMs > 0 && positionMs > durationMs) return durationMs;
    return positionMs;
  }

  /// Whole-number percent, floored, 0 to 100. Unknown duration gives 0.
  static int percent(int positionMs, int durationMs) {
    if (durationMs <= 0) return 0;
    final p = (positionMs * 100) ~/ durationMs;
    return p.clamp(0, 100);
  }

  static String recordKey(String lessonId, String sourceRef) =>
      '$lessonId|$sourceRef';

  static Map<String, dynamic> newRecord(
      {required String lessonId,
      required String sourceRef,
      required String contentType,
      required DateTime now}) {
    if (lessonId.trim().isEmpty) {
      throw const FormatException('معرّف الدرس مطلوب');
    }
    if (sourceRef.trim().isEmpty) {
      throw const FormatException('مرجع الملف مطلوب');
    }
    return {
      'key': recordKey(lessonId, sourceRef),
      'lessonId': lessonId,
      'sourceRef': sourceRef,
      'contentType': contentType,
      'positionMs': 0,
      'durationMs': 0,
      'percent': 0,
      'speed': 1.0,
      'bookmarks': <Map<String, dynamic>>[],
      'notes': '',
      'completedAt': null,
      'updatedAt': now.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic> find(List<Map<String, dynamic>> records,
          String lessonId, String sourceRef) =>
      records
          .where((r) => r['key'] == recordKey(lessonId, sourceRef))
          .firstOrNull ??
      const {};

  static List<Map<String, dynamic>> upsert(
      List<Map<String, dynamic>> records, Map<String, dynamic> record) {
    final others = records.where((r) => r['key'] != record['key']).toList();
    if (others.length >= maxRecords &&
        !records.any((r) => r['key'] == record['key'])) {
      throw FormatException('الحد الأقصى $maxRecords ملفاً مسموعاً');
    }
    return [...others, record];
  }

  /// Saves where the learner stopped. Completion is recorded when the end is reached.
  static Map<String, dynamic> savePosition(Map<String, dynamic> record,
      {required int positionMs,
      required int durationMs,
      required DateTime now}) {
    final duration = durationMs < 0 ? 0 : durationMs;
    final position = clampPosition(positionMs, duration);
    final reachedEnd = duration > 0 && position >= duration;
    return {
      ...record,
      'positionMs': position,
      'durationMs': duration,
      'percent': percent(position, duration),
      'completedAt': reachedEnd
          ? (record['completedAt'] ?? now.toUtc().toIso8601String())
          : record['completedAt'],
      'updatedAt': now.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic> setSpeed(
      Map<String, dynamic> record, double speed,
      {required DateTime now}) {
    if (!speeds.contains(speed)) {
      throw const FormatException('السرعة غير مدعومة');
    }
    return {
      ...record,
      'speed': speed,
      'updatedAt': now.toUtc().toIso8601String()
    };
  }

  static Map<String, dynamic> addBookmark(Map<String, dynamic> record,
      {required int positionMs, required String label, required DateTime now}) {
    final list = [
      ...((record['bookmarks'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
    ];
    if (list.length >= maxBookmarks) {
      throw FormatException('الحد الأقصى $maxBookmarks علامة');
    }
    final text = label.trim().isEmpty ? 'علامة' : label.trim();
    if (text.length > maxLabel) {
      throw FormatException('العنوان أطول من $maxLabel حرفاً');
    }
    final duration = (record['durationMs'] as int?) ?? 0;
    final at = clampPosition(positionMs, duration);
    list.add(
        {'positionMs': at, 'label': text, 'at': now.toUtc().toIso8601String()});
    list.sort(
        (a, b) => (a['positionMs'] as int).compareTo(b['positionMs'] as int));
    return {
      ...record,
      'bookmarks': list,
      'updatedAt': now.toUtc().toIso8601String()
    };
  }

  static Map<String, dynamic> removeBookmark(
      Map<String, dynamic> record, int index) {
    final list = [
      ...((record['bookmarks'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
    ];
    if (index < 0 || index >= list.length) {
      throw const FormatException('العلامة غير موجودة');
    }
    list.removeAt(index);
    return {...record, 'bookmarks': list};
  }

  /// Shape and range checks for a stored record.
  static List<String> validate(Map<String, dynamic> r) {
    final issues = <String>[];
    final lesson = r['lessonId'];
    final source = r['sourceRef'];
    if (lesson is! String || lesson.trim().isEmpty) {
      issues.add('معرّف الدرس مفقود');
    }
    if (source is! String || source.trim().isEmpty) {
      issues.add('مرجع الملف مفقود');
    }
    if (r['key'] !=
        (lesson is String && source is String
            ? recordKey(lesson, source)
            : null)) {
      issues.add('مفتاح السجل لا يطابق الدرس والملف');
    }
    final position = r['positionMs'];
    final duration = r['durationMs'];
    if (position is! int || position < 0) issues.add('موضع الاستماع غير صالح');
    if (duration is! int || duration < 0) issues.add('المدة غير صالحة');
    if (position is int &&
        duration is int &&
        duration > 0 &&
        position > duration) {
      issues.add('موضع الاستماع يتجاوز المدة');
    }
    if (!speeds.contains(r['speed'])) issues.add('السرعة المحفوظة غير مدعومة');
    final marks =
        ((r['bookmarks'] as List?) ?? const []).whereType<Map>().toList();
    if (marks.length > maxBookmarks) issues.add('عدد العلامات يتجاوز الحد');
    for (final m in marks) {
      final at = m['positionMs'];
      if (at is! int ||
          at < 0 ||
          (duration is int && duration > 0 && at > duration)) {
        issues.add('علامة خارج المدة');
        break;
      }
    }
    return issues;
  }
}
