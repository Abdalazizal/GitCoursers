import 'home_hub.dart';

/// Recorded foreground study sessions. The stop time represents the user's
/// registration, not independent proof of study or learning mastery.
class HomeFocus {
  static const historyKey = 'home_focus_history_v1';
  static const activeKey = 'home_focus_active_v1';

  static List<String> validateHistory(List<Map<String, dynamic>> records) {
    final errors = <String>[];
    final ids = <String>{};
    for (final row in records) {
      if (row['id'] is! String ||
          (row['id'] as String).isEmpty ||
          !ids.add(row['id'] as String)) {
        errors.add('معرف جلسة مفقود أو مكرر');
      }
      final seconds = row['seconds'];
      if (seconds is! int || seconds < 1 || seconds > 86400) {
        errors.add('مدة جلسة غير صحيحة');
      }
      if (row['title'] is! String || (row['title'] as String).trim().isEmpty) {
        errors.add('عنوان جلسة مفقود');
      }
      if (DateTime.tryParse(row['endedAt']?.toString() ?? '') == null) {
        errors.add('تاريخ جلسة غير صحيح');
      }
      errors.addAll(validateIntervals(row));
    }
    return errors;
  }

  static List<String> validateActive(List<Map<String, dynamic>> records) {
    if (records.isEmpty) return const [];
    if (records.length != 1) return ['لا يمكن تخزين أكثر من جلسة نشطة'];
    final row = records.single;
    if (row['id'] is! String ||
        (row['id'] as String).isEmpty ||
        row['title'] is! String ||
        (row['title'] as String).trim().isEmpty ||
        row['seconds'] is! int ||
        (row['seconds'] as int) < 0 ||
        (row['seconds'] as int) > 86400) {
      return ['جلسة نشطة غير صالحة'];
    }
    if (row['targetSeconds'] != null &&
        (row['targetSeconds'] is! int ||
            (row['targetSeconds'] as int) < 1 ||
            (row['targetSeconds'] as int) > 28800)) {
      return ['هدف الثواني غير صالح'];
    }
    if (row['targetMinutes'] != null &&
        (row['targetMinutes'] is! int ||
            (row['targetMinutes'] as int) < 1 ||
            (row['targetMinutes'] as int) > 480)) {
      return ['هدف جلسة تركيز غير صالح'];
    }
    if (row['startedAt'] != null &&
        DateTime.tryParse(row['startedAt'].toString()) == null) {
      return ['وقت بداية الجلسة غير صالح'];
    }
    return const [];
  }

  /// Validated, non-overlapping foreground intervals; never infer paused time.
  static List<Map<String, dynamic>> intervals(Map<String, dynamic> session) {
    final value = session['intervals'];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((v) => Map<String, dynamic>.from(v))
        .toList();
  }

  static List<String> validateIntervals(Map<String, dynamic> session) {
    final value = session['intervals'];
    if (value == null) return const [];
    if (value is! List || value.length > 10000) {
      return ['سجل فترات التركيز غير صالح'];
    }
    DateTime? lastEnd;
    var total = 0;
    for (final segment in intervals(session)) {
      final start = DateTime.tryParse(segment['start']?.toString() ?? '');
      final end = DateTime.tryParse(segment['end']?.toString() ?? '');
      if (start == null ||
          end == null ||
          !end.isAfter(start) ||
          (lastEnd != null && start.isBefore(lastEnd))) {
        return ['فترات التركيز متداخلة أو غير صالحة'];
      }
      total += end.difference(start).inSeconds;
      lastEnd = end;
    }
    if (intervals(session).length != value.length || total > 86400) {
      return ['فترات التركيز غير صالحة'];
    }
    return const [];
  }

  static Map<String, dynamic> _closeInterval(
      Map<String, dynamic> active, DateTime now) {
    final started = DateTime.tryParse(active['startedAt']?.toString() ?? '');
    if (started == null || !now.isAfter(started)) return active;
    final seconds = now.difference(started).inSeconds.clamp(0, 86400).toInt();
    if (seconds < 1) return active;
    return {
      ...active,
      'intervals': [
        ...intervals(active),
        {
          'start': started.toUtc().toIso8601String(),
          'end':
              started.add(Duration(seconds: seconds)).toUtc().toIso8601String(),
        }
      ]
    };
  }

  /// New sessions can use exact seconds; legacy records keep minute precision.
  static int? targetSeconds(Map<String, dynamic> session) {
    final exact = session['targetSeconds'];
    if (exact is int && exact >= 1 && exact <= 28800) return exact;
    final minutes = session['targetMinutes'];
    if (minutes is int && minutes >= 1 && minutes <= 480) return minutes * 60;
    return null;
  }

  static int elapsed(Map<String, dynamic> active, DateTime now) {
    final prior = active['seconds'] is int ? active['seconds'] as int : 0;
    final started = DateTime.tryParse(active['startedAt']?.toString() ?? '');
    if (started == null) return prior;
    // Capped to prevent corrupted clocks from producing huge durations.
    final increment = now.difference(started).inSeconds.clamp(0, 86400).toInt();
    return (prior + increment).clamp(0, 86400).toInt();
  }

  /// Snapshots only confirmed foreground seconds. After a forced termination,
  /// restore the saved checkpoint in a *paused* state: no background time is
  /// inferred from a stale wall-clock timestamp.
  static Map<String, dynamic> recover(Map<String, dynamic> saved) => {
        ...saved,
        'startedAt': null,
      };

  /// Durable periodic checkpoint during an active session; the next interval
  /// starts at [now] only after this snapshot has been saved.
  static Map<String, dynamic> checkpoint(
          Map<String, dynamic> active, DateTime now) =>
      {
        ..._closeInterval(active, now),
        'seconds': elapsed(active, now),
        'startedAt': now.toUtc().toIso8601String(),
      };

  static Map<String, dynamic> paused(
          Map<String, dynamic> active, DateTime now) =>
      {
        ..._closeInterval(active, now),
        'seconds': elapsed(active, now),
        'startedAt': null,
      };

  static Map<String, dynamic> finish(
      Map<String, dynamic> active, DateTime now) {
    final seconds = elapsed(active, now);
    final closed = _closeInterval(active, now);
    if (seconds < 1) throw const FormatException('Session too short');
    return {
      'id': active['id'],
      'title': active['title'],
      'taskId': active['taskId'],
      'seconds': seconds,
      'endedAt': now.toUtc().toIso8601String(),
      if (active['targetMinutes'] is int)
        'targetMinutes': active['targetMinutes'],
      if (active['targetSeconds'] is int)
        'targetSeconds': active['targetSeconds'],
      'source': 'foreground_timer',
      if (closed.containsKey('intervals')) 'intervals': intervals(closed),
    };
  }

  static Map<String, int> overview(
      List<Map<String, dynamic>> history, DateTime now) {
    var today = 0;
    var week = 0;
    final todayKey = HomeHub.day(now);
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    for (final row in history) {
      final ended =
          DateTime.tryParse(row['endedAt']?.toString() ?? '')?.toLocal();
      if (ended == null || ended.isAfter(now)) continue;
      final seconds = row['seconds'] is int ? row['seconds'] as int : 0;
      if (seconds <= 0) continue;
      if (HomeHub.day(ended) == todayKey) today += seconds;
      if (!ended.isBefore(monday)) week += seconds;
    }
    return {
      'todaySeconds': today,
      'weekSeconds': week,
      'sessions': history.length
    };
  }

  static List<int> weeklySeconds(
      List<Map<String, dynamic>> history, DateTime now) {
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - 1));
    final counts = List<int>.filled(7, 0);
    for (final row in history) {
      final ended =
          DateTime.tryParse(row['endedAt']?.toString() ?? '')?.toLocal();
      if (ended == null || ended.isAfter(now)) continue;
      final localDate = DateTime(ended.year, ended.month, ended.day);
      final day = localDate.difference(monday).inDays;
      if (day < 0 || day >= 7) continue;
      final seconds = row['seconds'];
      if (seconds is int && seconds > 0) counts[day] += seconds;
    }
    return counts;
  }
}
