/// Public, read-only institutional course outlines. These are descriptive
/// catalog records, not official enrollment, progress or certificate evidence.
abstract final class AcademyCourseCloud {
  static const levels = <String, String>{
    'beginner': 'مبتدئ',
    'intermediate': 'متوسط',
    'advanced': 'متقدم',
  };

  static const deliveryModes = <String, String>{
    'self_paced': 'ذاتي التعلم',
    'live_online': 'مباشر عن بُعد',
    'in_person': 'حضوري',
    'blended': 'مدمج',
  };

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  static final _code = RegExp(r'^[A-Za-z0-9_-]{2,32}$');

  /// One line per unit: identifier | title | outcome | exact seconds.
  /// Incomplete drafts may have no units; other lines are always strict.
  static List<Map<String, dynamic>> parseOutline(String source) {
    if (source.trim().isEmpty) return [];
    final lines = source.split('\n');
    if (lines.length > 100) {
      throw const FormatException('لا يسمح بأكثر من 100 وحدة في الدورة');
    }
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    var total = 0;
    for (var index = 0; index < lines.length; index++) {
      final parts = lines[index].split('|').map((v) => v.trim()).toList();
      if (parts.length != 4 ||
          !_id.hasMatch(parts[0]) ||
          !seen.add(parts[0]) ||
          parts[1].isEmpty ||
          parts[1].length > 160 ||
          parts[2].isEmpty ||
          parts[2].length > 300) {
        throw FormatException('راجع تنسيق وبيانات الوحدة ${index + 1}');
      }
      final seconds = int.tryParse(parts[3]);
      if (seconds == null || seconds < 1 || seconds > 86400) {
        throw FormatException(
            'مدة الوحدة ${index + 1} يجب أن تكون من 1 إلى 86400 ثانية');
      }
      total += seconds;
      if (total > 864000) {
        throw const FormatException('إجمالي الدورة يتجاوز 864000 ثانية');
      }
      result.add({
        'id': parts[0],
        'title': parts[1],
        'outcome': parts[2],
        'durationSeconds': seconds,
      });
    }
    return result;
  }

  static String outlineText(Object? source) {
    if (source is! List) return '';
    return source
        .whereType<Map>()
        .map((item) => '${item['id'] ?? ''} | ${item['title'] ?? ''} | '
            '${item['outcome'] ?? ''} | ${item['durationSeconds'] ?? ''}')
        .join('\n');
  }

  /// Fail closed on malformed or cross-program published records.
  static Map<String, dynamic>? publishedCourse(Object? raw,
      {required String programId, String? institutionId}) {
    if (raw is! Map ||
        raw['type'] != 'course' ||
        raw['status'] != 'published' ||
        raw['parentId'] != programId ||
        (institutionId != null && raw['institutionId'] != institutionId)) {
      return null;
    }
    final id = raw['recordId'];
    final title = raw['title'];
    final code = raw['courseCode'];
    final level = raw['level'];
    final mode = raw['deliveryMode'];
    final percent = raw['completionPercent'];
    final outcomes = raw['learningOutcomes'];
    final instructors = raw['instructors'];
    final outline = raw['outline'];
    final seconds = raw['plannedSeconds'];
    if (id is! String ||
        !_id.hasMatch(id) ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 180 ||
        code is! String ||
        !_code.hasMatch(code) ||
        !levels.containsKey(level) ||
        !deliveryModes.containsKey(mode) ||
        percent is! int ||
        percent < 1 ||
        percent > 100 ||
        outcomes is! List ||
        outcomes.isEmpty ||
        outcomes.length > 12 ||
        outcomes
            .any((v) => v is! String || v.trim().isEmpty || v.length > 300) ||
        instructors is! List ||
        instructors.isEmpty ||
        instructors.length > 10 ||
        instructors
            .any((v) => v is! String || v.trim().isEmpty || v.length > 80) ||
        instructors.map((v) => (v as String).trim()).toSet().length !=
            instructors.length ||
        outline is! List ||
        outline.isEmpty ||
        outline.length > 100 ||
        seconds is! int ||
        seconds < 1 ||
        seconds > 864000) {
      return null;
    }
    final units = <Map<String, dynamic>>[];
    final seen = <String>{};
    var sum = 0;
    for (final item in outline) {
      if (item is! Map || item.length != 4) return null;
      final unitId = item['id'];
      final unitTitle = item['title'];
      final outcome = item['outcome'];
      final duration = item['durationSeconds'];
      if (unitId is! String ||
          !_id.hasMatch(unitId) ||
          !seen.add(unitId) ||
          unitTitle is! String ||
          unitTitle.trim().isEmpty ||
          unitTitle.length > 160 ||
          outcome is! String ||
          outcome.trim().isEmpty ||
          outcome.length > 300 ||
          duration is! int ||
          duration < 1 ||
          duration > 86400) {
        return null;
      }
      sum += duration;
      units.add({
        'id': unitId,
        'title': unitTitle,
        'outcome': outcome,
        'durationSeconds': duration
      });
    }
    if (sum != seconds) return null;
    final description = raw['description'];
    final requirements = raw['entryRequirements'];
    return {
      'id': id,
      'title': title,
      'code': code,
      'description': description is String ? description : '',
      'requirements': requirements is String ? requirements : '',
      'level': level,
      'mode': mode,
      'completionPercent': percent,
      'outcomes': List<String>.from(outcomes),
      'instructors': List<String>.from(instructors),
      'outline': units,
      'seconds': seconds,
    };
  }

  static String exactDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final rest = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${rest.toString().padLeft(2, '0')}';
  }
}
