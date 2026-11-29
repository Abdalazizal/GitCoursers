/// Student-controlled reading/playback checkpoints. This release stores the
/// position explicitly; integration with native media seek is not implied.
class HomeResume {
  static const key = 'home_resume_points_v1';
  static const kinds = <String, String>{
    'lesson': 'درس',
    'book': 'كتاب',
    'lecture': 'محاضرة',
    'note': 'ملخص',
    'pdf': 'ملف PDF محلي',
  };

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final issues = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      final kind = row['kind'];
      final id = row['contentId'];
      final position = row['position'];
      final total = row['total'];
      if (!kinds.containsKey(kind) ||
          id is! String ||
          id.trim().isEmpty ||
          !seen.add('$kind::$id') ||
          row['id'] != '$kind::$id') {
        issues.add('مرجع محتوى غير صالح أو مكرر');
      }
      if (row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 160) {
        issues.add('عنوان مرجع غير صالح');
      }
      if (position is! int ||
          total is! int ||
          total < 1 ||
          total > 10000000 ||
          position < 0 ||
          position > total) {
        issues.add('موضع توقف غير صالح');
      }
      if (DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null) {
        issues.add('وقت حفظ المرجع غير صالح');
      }
    }
    return issues;
  }

  static List<Map<String, dynamic>> upsert(
    List<Map<String, dynamic>> rows, {
    required String kind,
    required String contentId,
    required String title,
    required int position,
    required int total,
    required DateTime now,
  }) {
    final id = '$kind::$contentId';
    final next = rows.map((e) => Map<String, dynamic>.from(e)).toList();
    final index = next.indexWhere((row) => row['id'] == id);
    final row = <String, dynamic>{
      'id': id,
      'title': title.trim(),
      'kind': kind,
      'contentId': contentId,
      'position': position,
      'total': total,
      'updatedAt': now.toUtc().toIso8601String(),
    };
    if (index < 0) {
      next.add(row);
    } else {
      next[index] = row;
    }
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static List<Map<String, dynamic>> remove(
          List<Map<String, dynamic>> rows, String id) =>
      rows
          .where((r) => r['id'] != id)
          .map((r) => Map<String, dynamic>.from(r))
          .toList();

  static List<Map<String, dynamic>> recent(List<Map<String, dynamic>> rows,
      {int max = 5}) {
    final result = rows.map((e) => Map<String, dynamic>.from(e)).toList();
    result.sort((a, b) =>
        (DateTime.tryParse(b['updatedAt']?.toString() ?? '') ?? DateTime(1970))
            .compareTo(DateTime.tryParse(a['updatedAt']?.toString() ?? '') ??
                DateTime(1970)));
    return result.take(max < 0 ? 0 : max).toList();
  }
}
