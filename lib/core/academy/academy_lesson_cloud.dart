/// Structured, read-only lesson content inside a published institutional course.
/// These are reviewed catalog materials, never progress or assessment evidence.
abstract final class AcademyLessonCloud {
  static final _identifier = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  static const labels = <String, String>{
    'text': 'نص تعليمي',
    'video': 'فيديو',
    'file': 'ملف خارجي',
    'link': 'مرجع خارجي',
  };

  /// One block per line: kind | label | text-or-HTTPS-URL.
  static List<Map<String, dynamic>> parseBlocks(String text) {
    if (text.trim().isEmpty) return [];
    final lines = text.split('\n');
    if (lines.length > 20) {
      throw const FormatException('الحد الأعلى 20 قطعة محتوى للدرس');
    }
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].split('|').map((v) => v.trim()).toList();
      if (parts.length != 3 ||
          !labels.containsKey(parts[0]) ||
          parts[1].isEmpty ||
          parts[1].length > 160 ||
          parts[2].isEmpty) {
        throw FormatException('تنسيق قطعة المحتوى ${i + 1} غير صالح');
      }
      final kind = parts[0];
      if (kind == 'text') {
        if (parts[2].length > 3000) {
          throw FormatException('نص القطعة ${i + 1} طويل جدًا');
        }
        result.add({'kind': kind, 'title': parts[1], 'body': parts[2]});
      } else {
        final uri = Uri.tryParse(parts[2]);
        final host = uri?.host.toLowerCase() ?? '';
        if (parts[2].length > 1000 ||
            uri?.scheme != 'https' ||
            uri?.userInfo.isNotEmpty == true ||
            uri?.hasFragment == true ||
            !host.contains('.') ||
            host.endsWith('.') ||
            host == 'localhost' ||
            host.endsWith('.localhost') ||
            host.startsWith('127.') ||
            host.startsWith('10.') ||
            host.startsWith('192.168.') ||
            host.startsWith('169.254.') ||
            host.startsWith('0.') ||
            RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host)) {
          throw FormatException(
              'يجب استخدام رابط HTTPS خارجي آمن للقطعة ${i + 1}');
        }
        result.add({'kind': kind, 'title': parts[1], 'url': parts[2]});
      }
    }
    return result;
  }

  static String blocksText(Object? raw) {
    if (raw is! List) return '';
    return raw
        .whereType<Map>()
        .map((item) => '${item['kind'] ?? ''} | ${item['title'] ?? ''} | '
            '${item['kind'] == 'text' ? item['body'] ?? '' : item['url'] ?? ''}')
        .join('\n');
  }

  static List<String> parsePrerequisites(String source) {
    if (source.trim().isEmpty) return [];
    final ids = source.split(RegExp(r'[,،\n]')).map((v) => v.trim()).toList();
    if (ids.length > 8 ||
        ids.any((id) => !_identifier.hasMatch(id)) ||
        ids.toSet().length != ids.length) {
      throw const FormatException('متطلبات الدرس: حتى 8 معرفات فريدة وصحيحة');
    }
    return ids;
  }

  /// Reject malformed, unpublished and cross-course/cross-institution records.
  static Map<String, dynamic>? publishedLesson(
    Object? raw, {
    required String courseId,
    required Set<String> unitIds,
    String? institutionId,
  }) {
    if (raw is! Map ||
        raw['type'] != 'lesson' ||
        raw['status'] != 'published' ||
        raw['parentId'] != courseId ||
        (institutionId != null && raw['institutionId'] != institutionId)) {
      return null;
    }
    final id = raw['recordId'];
    final title = raw['title'];
    final unitId = raw['unitId'];
    final sequence = raw['sequence'];
    final duration = raw['durationSeconds'];
    final prerequisites = raw['prerequisites'];
    final blocks = raw['contentBlocks'];
    if (id is! String ||
        !_identifier.hasMatch(id) ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 180 ||
        unitId is! String ||
        !unitIds.contains(unitId) ||
        sequence is! int ||
        sequence < 1 ||
        sequence > 100 ||
        duration is! int ||
        duration < 1 ||
        duration > 86400 ||
        prerequisites is! List ||
        prerequisites.length > 8 ||
        prerequisites.any((v) => v is! String || !_identifier.hasMatch(v)) ||
        prerequisites.toSet().length != prerequisites.length ||
        blocks is! List ||
        blocks.isEmpty ||
        blocks.length > 20) {
      return null;
    }
    final safeBlocks = <Map<String, String>>[];
    for (final item in blocks) {
      if (item is! Map ||
          !labels.containsKey(item['kind']) ||
          item['title'] is! String ||
          (item['title'] as String).trim().isEmpty ||
          (item['title'] as String).length > 160) {
        return null;
      }
      if (item['kind'] == 'text') {
        if (item.length != 3 ||
            item['body'] is! String ||
            (item['body'] as String).trim().isEmpty ||
            (item['body'] as String).length > 3000) {
          return null;
        }
        safeBlocks.add({
          'kind': 'text',
          'title': item['title'] as String,
          'body': item['body'] as String
        });
      } else {
        if (item.length != 3 || item['url'] is! String) return null;
        try {
          parseBlocks('${item['kind']} | ${item['title']} | ${item['url']}');
        } on FormatException {
          return null;
        }
        safeBlocks.add({
          'kind': item['kind'] as String,
          'title': item['title'] as String,
          'url': item['url'] as String
        });
      }
    }
    return {
      'id': id,
      'title': title,
      'unitId': unitId,
      'sequence': sequence,
      'durationSeconds': duration,
      'description': raw['description'] is String ? raw['description'] : '',
      'prerequisites': List<String>.from(prerequisites),
      'blocks': safeBlocks
    };
  }
}
