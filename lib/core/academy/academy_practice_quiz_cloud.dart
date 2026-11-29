import 'dart:convert';
import 'dart:math';

/// UI validation only; the callable is the authority for all quiz grading.
class AcademyPracticeQuizCloud {
  static final _id = RegExp(r'^qz_[A-Za-z0-9_-]{22}$');
  static final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static const statuses = <String, String>{
    'draft': 'مسودة',
    'submitted': 'قيد الاعتماد',
    'published': 'منشور',
    'rejected': 'أُعيد للمؤلف',
    'revoked': 'سُحب النشر',
  };
  static String newId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    return 'qz_${base64UrlEncode(bytes).replaceAll('=', '')}';
  }

  static bool validDate(String value) {
    if (value.isEmpty) return true;
    if (!_date.hasMatch(value) || value.startsWith('0000-')) return false;
    final y = int.parse(value.substring(0, 4)),
        m = int.parse(value.substring(5, 7)),
        d = int.parse(value.substring(8, 10));
    if (y < 1 || m < 1 || m > 12 || d < 1) return false;
    final dt = DateTime.utc(y, m, d);
    return dt.year == y && dt.month == m && dt.day == d;
  }

  static bool validQuestions(List<Map<String, dynamic>> qs) {
    if (qs.length < 2 || qs.length > 8) return false;
    for (final q in qs) {
      final prompt = q['prompt'],
          options = q['options'],
          correct = q['correctIndex'];
      if (prompt is! String ||
          prompt.trim().length < 6 ||
          prompt.length > 350 ||
          options is! List ||
          options.length < 2 ||
          options.length > 4 ||
          options
              .any((o) => o is! String || o.trim().isEmpty || o.length > 150) ||
          options
                  .map((o) => o.toString().trim().toLowerCase())
                  .toSet()
                  .length !=
              options.length ||
          correct is! int ||
          correct < 0 ||
          correct >= options.length) {
        return false;
      }
    }
    return true;
  }

  static List<Map<String, dynamic>> parse(dynamic value,
      {required String lessonId, required bool staff}) {
    if (value is! List) return [];
    final result = <Map<String, dynamic>>[], ids = <String>{};
    for (final entry in value) {
      if (entry is! Map) continue;
      final row = Map<String, dynamic>.from(entry), id = row['quizId'];
      if (id is! String ||
          !_id.hasMatch(id) ||
          !ids.add(id) ||
          row['lessonId'] != lessonId ||
          row['revision'] is! int ||
          !statuses.containsKey(row['status']) ||
          (!staff && row['status'] != 'published') ||
          row['title'] is! String ||
          row['questions'] is! List ||
          (row['questions'] as List).length < 2) {
        continue;
      }
      // A student must never be asked to handle a leaked answer key.
      if (!staff &&
          (row['questions'] as List)
              .any((q) => q is! Map || q.containsKey('correctIndex'))) {
        continue;
      }
      result.add(row);
    }
    return result;
  }
}
