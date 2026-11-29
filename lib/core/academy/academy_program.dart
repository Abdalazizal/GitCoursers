import 'academy_duration.dart';

/// Local programme authoring, curriculum and learner-device planning utilities.
/// Neither certificate eligibility nor seat limits constitute a server-issued
/// credential or an institutional enrollment. Those require authorised services.
class AcademyProgram {
  static const maxInstructors = 10;
  static const maxNameLength = 80;
  static const maxCertificateLength = 120;
  static const completedStatus = 2;
  static const maxSeats = 100000;
  static const deliveryModes = <String, String>{
    'self_paced': 'ذاتي التعلم',
    'live_online': 'مباشر عن بُعد',
    'in_person': 'حضوري',
    'blended': 'مدمج (حضوري وعن بُعد)',
  };

  /// Trimmed, unique instructor names; rejects invalid and oversized entries.
  static List<String> cleanInstructors(Object? raw) {
    if (raw is! List) return [];
    final out = <String>[];
    for (final value in raw) {
      if (value is! String) continue;
      final text = value.trim();
      if (text.isEmpty || text.length > maxNameLength || out.contains(text)) {
        continue;
      }
      out.add(text);
      if (out.length == maxInstructors) break;
    }
    return out;
  }

  /// Strict Gregorian YYYY-MM-DD; DateTime.parse by itself normalizes bad days.
  /// Missing values remain valid for older draft curriculum records.
  static bool validDate(Object? raw) {
    if (raw == null || raw == '') return true;
    if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
      return false;
    }
    final year = int.parse(raw.substring(0, 4));
    final month = int.parse(raw.substring(5, 7));
    final day = int.parse(raw.substring(8, 10));
    if (year < 1 ||
        year > 9999 ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      return false;
    }
    final parsed = DateTime.utc(year, month, day);
    return parsed.year == year && parsed.month == month && parsed.day == day;
  }

  /// Completion threshold from 1 to 100, or null when absent or invalid.
  static int? completionPercent(Object? raw) {
    if (raw is! int || raw < 1 || raw > 100) return null;
    return raw;
  }

  static bool validCapacity(Object? raw) =>
      raw == null || (raw is int && raw >= 1 && raw <= maxSeats);

  static bool validDeliveryMode(Object? raw) =>
      raw == null || (raw is String && deliveryModes.containsKey(raw));

  /// Only active descendants contribute to the on-device programme outline.
  /// Safely handles bad/cyclic parent links without hanging the UI.
  static Map<String, int> outline(
      String programId, List<Map<String, dynamic>> nodes) {
    final children = <String, List<Map<String, dynamic>>>{};
    for (final node in nodes) {
      if (node['archived'] == true || node['parentId'] == null) continue;
      children.putIfAbsent(node['parentId'].toString(), () => []).add(node);
    }
    final ids = <String>{programId};
    final queue = <String>[programId];
    var courses = 0, units = 0, lessons = 0, seconds = 0;
    while (queue.isNotEmpty) {
      for (final child
          in children[queue.removeLast()] ?? const <Map<String, dynamic>>[]) {
        final id = child['id']?.toString();
        if (id == null || !ids.add(id)) continue;
        switch (child['type']) {
          case 'course':
            courses++;
            break;
          case 'unit':
            units++;
            break;
          case 'lesson':
            lessons++;
            seconds += AcademyDuration.seconds(child);
            break;
        }
        queue.add(id);
      }
    }
    return {
      'courses': courses,
      'units': units,
      'lessons': lessons,
      'seconds': seconds
    };
  }

  /// Lesson counts from local progress: this is NOT a verified LMS result.
  static Map<String, int> progress(
      String programId,
      List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progressRows) {
    final children = <String, List<Map<String, dynamic>>>{};
    for (final node in nodes) {
      if (node['archived'] == true || node['parentId'] == null) continue;
      children.putIfAbsent(node['parentId'].toString(), () => []).add(node);
    }
    final lessonIds = <String>{};
    final queue = <String>[programId];
    final seen = <String>{};
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      if (!seen.add(id)) continue;
      for (final child in children[id] ?? const <Map<String, dynamic>>[]) {
        final childId = child['id']?.toString();
        if (childId == null) continue;
        if (child['type'] == 'lesson') lessonIds.add(childId);
        if (!seen.contains(childId)) queue.add(childId);
      }
    }
    final completedIds = {
      for (final row in progressRows)
        if (row['status'] == completedStatus) row['id'].toString()
    };
    final completed = lessonIds.where(completedIds.contains).length;
    final lessons = lessonIds.length;
    return {
      'lessons': lessons,
      'completed': completed,
      'percent': lessons == 0 ? 0 : completed * 100 ~/ lessons,
    };
  }

  /// A *local indicator* only; a real credential needs server verification.
  static String certificateStatus(
      {required Map<String, int> progress,
      required int? threshold,
      required String certificateTitle}) {
    if (threshold == null) return 'حدد نسبة الإتمام أولاً';
    if (certificateTitle.trim().isEmpty) return 'لم يُحدد عنوان الشهادة';
    final percent = progress['percent'] ?? 0;
    if (percent < threshold) {
      return 'لم يصل إلى نسبة الإتمام بعد: $percent% من $threshold%';
    }
    return 'مؤهل للشهادة: $percent%';
  }

  /// Hard blockers for local publication, not institution-wide authorisation.
  static List<String> publishIssues(
      Map<String, dynamic> program, List<Map<String, dynamic>> nodes) {
    if (program['type'] != 'program') return const [];
    final issues = <String>[];
    if (cleanInstructors(program['instructors']).isEmpty) {
      issues.add('حدد مدرّساً واحداً على الأقل قبل نشر البرنامج');
    }
    if (completionPercent(program['completionPercent']) == null) {
      issues.add('حدد نسبة إتمام صحيحة من 1 إلى 100 قبل النشر');
    }
    if (outline(program['id'].toString(), nodes)['courses'] == 0) {
      issues.add('أضف دورة واحدة على الأقل قبل نشر البرنامج');
    }
    final start = program['startDate'], end = program['endDate'];
    if (start is String &&
        end is String &&
        start.isNotEmpty &&
        end.isNotEmpty &&
        start.compareTo(end) > 0) {
      issues.add('تاريخ بداية البرنامج يجب ألا يكون بعد تاريخ نهايته');
    }
    return issues;
  }

  /// Field-level checks used by the shared curriculum integrity validation.
  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'program') return const [];
    final id = node['id'];
    final issues = <String>[];
    final rawInstructors = node['instructors'];
    if (rawInstructors != null &&
        (rawInstructors is! List ||
            cleanInstructors(rawInstructors).length != rawInstructors.length)) {
      issues.add('قائمة مدرّسين غير صالحة: $id');
    }
    if (!validDate(node['startDate']) ||
        !validDate(node['endDate']) ||
        !validDate(node['enrollmentDeadline'])) {
      issues.add('تاريخ البرنامج غير صالح (YYYY-MM-DD): $id');
    } else {
      final start = node['startDate']?.toString() ?? '';
      final end = node['endDate']?.toString() ?? '';
      final deadline = node['enrollmentDeadline']?.toString() ?? '';
      if (start.isNotEmpty && end.isNotEmpty && start.compareTo(end) > 0) {
        issues.add('تاريخ بداية البرنامج بعد نهايته: $id');
      }
      if (end.isNotEmpty &&
          deadline.isNotEmpty &&
          deadline.compareTo(end) > 0) {
        issues.add('آخر موعد للالتحاق بعد نهاية البرنامج: $id');
      }
    }
    final threshold = node['completionPercent'];
    if (threshold != null && completionPercent(threshold) == null) {
      issues.add('نسبة الإتمام غير صالحة: $id');
    }
    final certificate = node['certificateTitle'];
    if (certificate != null &&
        (certificate is! String || certificate.length > maxCertificateLength)) {
      issues.add('عنوان الشهادة غير صالح: $id');
    }
    if (!validDeliveryMode(node['deliveryMode'])) {
      issues.add('نمط تقديم البرنامج غير مدعوم: $id');
    }
    if (!validCapacity(node['seatCapacity'])) {
      issues.add('سعة البرنامج غير صالحة (1–$maxSeats): $id');
    }
    return issues;
  }
}
