import 'dart:convert';
import 'dart:math';

/// Practice-only validation. Never treats training feedback as an official grade.
class AcademyTrainingCloud {
  static final _id = RegExp(r'^hw_[A-Za-z0-9_-]{22}$');
  static final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static const statuses = <String, String>{
    'draft': 'مسودة',
    'submitted': 'قيد المراجعة',
    'published': 'منشور',
    'rejected': 'معاد للتصحيح',
    'revoked': 'مسحوب',
  };
  static const submissionStates = <String, String>{
    'submitted': 'بانتظار مراجعة المعلم',
    'returned': 'أُعيد للتعديل',
    'reviewed': 'تمت المراجعة التدريبية',
  };

  static String newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return 'hw_${base64UrlEncode(bytes).replaceAll('=', '')}';
  }

  static bool validId(String value) => _id.hasMatch(value);

  static bool validDate(String value) {
    if (value.isEmpty) return true;
    if (!_date.hasMatch(value) || value.startsWith('0000-')) return false;
    final year = int.parse(value.substring(0, 4));
    final month = int.parse(value.substring(5, 7));
    final day = int.parse(value.substring(8, 10));
    if (year < 1 || month < 1 || month > 12 || day < 1) return false;
    final parsed = DateTime.utc(year, month, day);
    return parsed.year == year && parsed.month == month && parsed.day == day;
  }

  static bool validAssignment(
          {required String title,
          required String instructions,
          required String dueOn,
          required int maxAttempts}) =>
      title.trim().length >= 3 &&
      title.length <= 160 &&
      instructions.trim().length >= 15 &&
      instructions.length <= 6000 &&
      validDate(dueOn) &&
      maxAttempts >= 1 &&
      maxAttempts <= 3;

  static List<Map<String, dynamic>> assignments(dynamic value,
      {required String lessonId, required bool staff}) {
    if (value is! List) return [];
    final result = <Map<String, dynamic>>[];
    final known = <String>{};
    for (final raw in value) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final id = row['assignmentId'];
      final status = row['status'];
      if (id is! String ||
          !validId(id) ||
          !known.add(id) ||
          row['lessonId'] != lessonId ||
          status is! String ||
          !statuses.containsKey(status) ||
          (!staff && status != 'published') ||
          row['title'] is! String ||
          row['instructions'] is! String ||
          row['revision'] is! int ||
          (row['revision'] as int) < 1 ||
          row['maxAttempts'] is! int) {
        continue;
      }
      result.add(row);
    }
    return result;
  }
}
