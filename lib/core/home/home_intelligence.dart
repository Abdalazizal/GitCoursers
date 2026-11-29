import 'home_hub.dart';
import '../learning/study_duration.dart';

/// Explainable, deterministic recommendations. Scores are not AI predictions.
/// Every suggestion retains a stable source ID and a human-readable reason.
class HomeIntelligence {
  static List<Map<String, dynamic>> rank({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> subjects,
    required DateTime now,
    List<Map<String, dynamic>> reviewLessons = const [],
    int limit = 12,
    Map<String, int> weights = const {},
  }) {
    final today = HomeHub.day(now);
    final candidates = <Map<String, dynamic>>[];
    final seen = <String>{};
    void add(
        {required String type,
        required String id,
        required String title,
        required String reason,
        required int score,
        required int minutes,
        String? group}) {
      if (id.isEmpty || !seen.add('$type:$id')) return;
      final g = group ?? type;
      final weight = weights[g] ?? 100;
      score = (score * weight / 100).round();
      candidates.add({
        'type': type,
        'id': id,
        'title': title,
        'reason': reason,
        'score': score,
        'minutes': minutes.clamp(1, 120).toInt()
      });
    }

    for (final task in tasks) {
      if (task['done'] == true) continue;
      final date = HomeHub.validDate(task['date']);
      if (date == null) continue;
      final days =
          date.difference(DateTime(now.year, now.month, now.day)).inDays;
      // No false precision: a late task outranks one due today.
      final score = days < 0
          ? 110 + (-days).clamp(0, 25).toInt() * 2
          : days == 0
              ? 95
              : days <= 2
                  ? 60 - days * 5
                  : 20;
      add(
          type: 'task',
          id: task['id']?.toString() ?? '',
          title: task['title']?.toString() ?? 'مهمة',
          reason: days < 0
              ? 'تأخرت ${-days} يوم؛ يُفضل مراجعة موعدها'
              : days == 0
                  ? 'مستحقة اليوم ($today)'
                  : 'موعدها خلال $days يوم',
          score: score,
          minutes: task['minutes'] is int ? task['minutes'] as int : 25);
      if (candidates.isNotEmpty &&
          candidates.last['type'] == 'task' &&
          candidates.last['id'] == task['id']) {
        candidates.last['durationSeconds'] = StudyDuration.seconds(task);
      }
    }
    for (final review in reviewLessons) {
      final count = review['missedCount'];
      if (count is! int || count <= 0) continue;
      add(
          group: 'review',
          type: 'lesson',
          id: review['nodeId']?.toString() ?? '',
          title: 'مراجعة ${review['title'] ?? 'درس'}',
          reason: 'هذا الدرس مرتبط بسؤال تعثّر تذكّره $count مرة (رابط صريح)',
          score: 90 + count.clamp(0, 15).toInt(),
          minutes: 25);
    }
    final byId = {
      for (final row in progress) row['id']?.toString(): row['status']
    };
    for (final node in nodes) {
      if (byId[node['id']?.toString()] != 1) continue;
      add(
          group: 'progress',
          type: 'lesson',
          id: node['id']?.toString() ?? '',
          title: node['title']?.toString() ?? 'درس',
          reason: 'بدأت الدرس ولم تسجل إكماله',
          score: 75,
          minutes: 25);
    }
    for (final subject in subjects) {
      final value = subject['percent'];
      if (value is! num || value >= 70 || value < 0) continue;
      add(
          type: 'assessment',
          id: subject['subject']?.toString() ?? '',
          title: 'مراجعة ${subject['subject'] ?? 'مادة'}',
          reason: 'مؤشر التذكر الذاتي ${value.round()}%، وليس درجة إتقان',
          score: 70 + (70 - value).round().clamp(0, 25).toInt(),
          minutes: 20);
    }
    candidates.sort((a, b) {
      final score = (b['score'] as int).compareTo(a['score'] as int);
      return score != 0
          ? score
          : '${a['type']}:${a['id']}'.compareTo('${b['type']}:${b['id']}');
    });
    return candidates.take(limit.clamp(0, 100).toInt()).toList();
  }

  /// A suggested schedule, not an automatic commitment or task completion.
  /// Long tasks may be split into a study block; they are NOT marked done.
  static List<Map<String, dynamic>> sessionPlan(
      List<Map<String, dynamic>> ranked,
      {required int availableMinutes,
      int? availableSeconds}) {
    if (availableSeconds == null &&
        (availableMinutes < 1 || availableMinutes > 480)) {
      throw const FormatException('Available study time must be 1–480 minutes');
    }
    var left = availableSeconds ?? availableMinutes * 60;
    if (left < 1 || left > 28800) {
      throw const FormatException('Invalid seconds budget');
    }
    final result = <Map<String, dynamic>>[];
    for (final row in ranked) {
      if (left < 1) break;
      final estimate = StudyDuration.seconds(row) > 0
          ? StudyDuration.seconds(row)
          : (row['minutes'] is int ? row['minutes'] as int : 25) * 60;
      final block = estimate.clamp(1, left).toInt();
      result.add({
        ...row,
        'blockSeconds': block,
        'blockMinutes': StudyDuration.roundedMinutes(block)
      });
      left -= block;
    }
    return result;
  }

  /// Propose one-off calendar blocks. Existing linked tasks are not duplicated.
  /// Callers must show the draft and obtain permission before saving it.
  static List<Map<String, dynamic>> calendarDraft(
      List<Map<String, dynamic>> existing,
      List<Map<String, dynamic>> blocks,
      DateTime start,
      {int breakMinutes = 5,
      int? breakSeconds}) {
    if (breakSeconds == null && (breakMinutes < 0 || breakMinutes > 30)) {
      throw const FormatException('Invalid break');
    }
    final gap = breakSeconds ?? breakMinutes * 60;
    if (gap < 0 || gap > 1800) {
      throw const FormatException('Invalid seconds break');
    }
    final draft = existing.map((e) => Map<String, dynamic>.from(e)).toList();
    final seen = <String>{
      for (final e in draft) e['sourceRecommendationKey']?.toString() ?? ''
    };
    final linked = <String>{
      for (final e in draft)
        if (e['sourcePlanId'] is String) e['sourcePlanId'] as String
    };
    var cursor = start;
    for (final block in blocks) {
      final type = block['type']?.toString() ?? '';
      final id = block['id']?.toString() ?? '';
      if (id.isEmpty || !['task', 'lesson', 'assessment'].contains(type)) {
        continue;
      }
      final seconds = block['blockSeconds'] is int
          ? block['blockSeconds'] as int
          : (block['blockMinutes'] is int ? block['blockMinutes'] as int : 0) *
              60;
      if (seconds < 1 || seconds > 28800) continue;
      final link = '$type:$id';
      if (seen.contains(link) || (type == 'task' && linked.contains(id))) {
        continue;
      }
      seen.add(link);
      final title = block['title']?.toString() ?? 'جلسة مقترحة';
      final session = <String, dynamic>{
        'id': 'coach:${start.microsecondsSinceEpoch}:$link',
        'sourceRecommendationKey': link,
        if (type == 'task') 'sourcePlanId': id,
        if (type == 'lesson') 'sourceNodeId': id,
        'title': title,
        'subject': 'خطة مقترحة من الرئيسية',
        'startsAt': cursor.toIso8601String(),
        'durationMinutes': StudyDuration.roundedMinutes(seconds),
        'durationSeconds': seconds,
        'priority': 'normal',
        'category': 'study',
        'repeat': 'none',
        'done': false,
      };
      draft.add(session);
      cursor = cursor.add(Duration(seconds: seconds + gap));
    }
    return draft;
  }

  static String explainQuestion(
      String text, List<Map<String, dynamic>> ranked) {
    final query = text.trim();
    if (ranked.isEmpty) {
      return 'لا توجد مهام أو دروس ذات أولوية محفوظة بعد. ابدأ بتسجيل درس أو خطة دراسية.';
    }
    if (query.contains('متأخر')) {
      final late = ranked
          .where((r) => (r['reason']?.toString() ?? '').contains('تأخرت'))
          .length;
      return late == 0
          ? 'لا تظهر مهام متأخرة ضمن الأولويات الحالية.'
          : 'هناك $late مهام متأخرة بين أولوياتك. راجع تاريخ كل مهمة أو ابدأ بالأقدم.';
    }
    if (query.contains('ليش') ||
        query.contains('لماذا') ||
        query.contains('سبب')) {
      return 'اقترحت ${ranked.first['title']} أولاً لأن: ${ranked.first['reason']}.';
    }
    return 'أوصي أن تبدأ بـ«${ranked.first['title']}» لأن: ${ranked.first['reason']}. يمكنك تقسيم وقتك إلى جلسات قصيرة، ولا تُعتبر أي مهمة مكتملة دون تأكيدك.';
  }

  /// Only identify a repeat lateness pattern after a minimum sample size.
  static List<String> habits(List<Map<String, dynamic>> tasks,
      {int minSample = 5}) {
    final counts = List<int>.filled(7, 0);
    final overdue = List<int>.filled(7, 0);
    for (final task in tasks) {
      if (task['done'] != true) continue;
      final due = HomeHub.validDate(task['date']);
      final completion =
          DateTime.tryParse(task['completedAt']?.toString() ?? '');
      if (due == null || completion == null) continue;
      final weekday = due.weekday - 1;
      counts[weekday]++;
      if (HomeHub.day(completion.toLocal()).compareTo(HomeHub.day(due)) > 0) {
        overdue[weekday]++;
      }
    }
    const names = [
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد'
    ];
    return [
      for (var i = 0; i < 7; i++)
        if (counts[i] >= minSample && overdue[i] * 2 >= counts[i])
          'سُجل إنجاز ${overdue[i]} من ${counts[i]} مهام بعد موعدها في يوم ${names[i]}؛ يمكنك تجربة توزيع مختلف.'
    ];
  }

  /// No remote AI. Parses a few intent keywords and Arabic/Western digits.
  static int availableMinutes(String message, {int fallback = 60}) {
    final arabic = '٠١٢٣٤٥٦٧٨٩';
    var normalized = message;
    for (var i = 0; i < arabic.length; i++) {
      normalized = normalized.replaceAll(arabic[i], '$i');
    }
    final value = RegExp(r'\d+').firstMatch(normalized);
    if (value == null) {
      return (normalized.contains('نصف ساعة') || normalized.contains('نص ساعة'))
          ? 30
          : fallback;
    }
    var n = int.tryParse(value.group(0)!) ?? fallback;
    if (normalized.contains('ساعة') || normalized.contains('ساعه')) n *= 60;
    return n.clamp(1, 480).toInt();
  }
}
