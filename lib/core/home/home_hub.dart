import 'home_dynamic_cards.dart';
import 'studio_revision_log.dart';
import 'studio_design_versions.dart';
import 'studio_free_canvas.dart';
import 'home_card_visibility.dart';
import 'home_shortcut_advanced.dart';
import 'home_shortcut_profiles.dart';
import 'home_shortcut_automation.dart';
import 'recommendation_decision_log.dart';
import 'recommendation_study_windows.dart';
import 'home_layout.dart';
import '../learning/study_duration.dart';
import 'home_recommendation_controls.dart';
import 'home_shortcut_styles.dart';
import 'home_recommendation_weights.dart';

/// The first major section: a deterministic, offline-first home workspace.
/// This engine deliberately makes no claims of machine-learning inference.
class HomeHub {
  static const settingsKey = 'home_hub_settings_v1';
  static const sectionId = 'section_01';
  static const shortcutIds = <String>[
    'dashboard',
    'learning',
    'assessments',
    'planner',
    'workspace',
    'books',
    'lectures',
    'appearance',
    'focus',
    'coach',
    'alerts',
    'layout',
    'goals',
    'resume',
    'day',
    'doctor',
    'add_task',
    'summary',
    'search',
    'open_lesson',
  ];
  static const defaultShortcuts = <String>[
    'learning',
    'planner',
    'assessments',
    'books',
  ];

  static Map<String, dynamic> normalizeSettings(Map<String, dynamic>? raw) {
    final input = raw ?? const <String, dynamic>{};
    final exactGoal = input['dailyGoalSeconds'];
    final goal = input['dailyGoalMinutes'];
    final validExact =
        exactGoal is int && exactGoal >= 600 && exactGoal <= 28800;
    final validMinutes = goal is int && goal >= 10 && goal <= 480;
    // Seconds are canonical, but a minute-precision editor that changes only
    // dailyGoalMinutes leaves the pair inconsistent: that minutes value is the
    // newer user intent and must not be silently discarded.
    final goalSeconds = validExact &&
            !(validMinutes && goal != StudyDuration.roundedMinutes(exactGoal))
        ? exactGoal
        : (validMinutes ? goal * 60 : 3600);
    final rawShortcuts = input['shortcuts'];
    final values = rawShortcuts is List
        ? rawShortcuts.whereType<String>().toList()
        : [...defaultShortcuts];
    final shortcuts = <String>[];
    final normalizedCards = HomeLayout.normalize(input['layoutCards']);
    // One-time, non-destructive migration: keep hidden legacy cards hidden,
    // but surface the new study/goal/resume/quick-action tools for upgrades.
    if (input['layoutSchemaVersion'] != 2 && input['layoutCards'] is List) {
      for (final id in const [
        'smart_day',
        'goals',
        'resume',
        'quick_actions'
      ]) {
        if (!normalizedCards.contains(id)) normalizedCards.add(id);
      }
    }
    for (final value in values) {
      if (shortcutIds.contains(value) && !shortcuts.contains(value)) {
        shortcuts.add(value);
      }
    }
    return <String, dynamic>{
      'dailyGoalMinutes': StudyDuration.roundedMinutes(goalSeconds),
      'dailyGoalSeconds': goalSeconds,
      'shortcuts': shortcuts,
      'shortcutStyles': HomeShortcutStyles.normalize(
          input['shortcutStyles'], shortcutIds.toSet()),
      'shortcutProfiles': HomeShortcutProfiles.normalize(
          input['shortcutProfiles'], shortcutIds.toSet()),
      'shortcutContext':
          HomeShortcutAutomation.context(input['shortcutContext']),
      'shortcutDensity':
          HomeShortcutAutomation.density(input['shortcutDensity']),
      'shortcutTracking': input['shortcutTracking'] == true,
      'shortcutUsage': HomeShortcutAdvanced.usage(
          input['shortcutUsage'], shortcutIds.toSet()),
      'shortcutRules': HomeShortcutAdvanced.rules(
          input['shortcutRules'], shortcutIds.toSet()),
      'shortcutWorkflows': HomeShortcutAdvanced.workflows(
          input['shortcutWorkflows'], shortcutIds.toSet()),
      'shortcutLayout': HomeShortcutAdvanced.layout(input['shortcutLayout']),
      'shortcutSize': HomeShortcutAdvanced.size(input['shortcutSize']),
      'recommendationOpeningHour': input['recommendationOpeningHour'] is int &&
              (input['recommendationOpeningHour'] as int) >= 0 &&
              (input['recommendationOpeningHour'] as int) <= 20
          ? input['recommendationOpeningHour']
          : 8,
      'recommendationClosingHour': input['recommendationClosingHour'] is int &&
              (input['recommendationClosingHour'] as int) >= 21 &&
              (input['recommendationClosingHour'] as int) <= 24
          ? input['recommendationClosingHour']
          : 21,
      'recommendationRestDays': input['recommendationRestDays'] is List
          ? (input['recommendationRestDays'] as List)
              .whereType<int>()
              .where((d) => d >= 1 && d <= 7)
              .toSet()
              .toList()
          : <int>[],
      'recommendationWeekdayWindows': RecommendationStudyWindows.normalize(
          input['recommendationWeekdayWindows']),
      'recommendationDateExceptions':
          RecommendationStudyWindows.normalizeExceptions(
              input['recommendationDateExceptions']),
      'recommendationWeights':
          HomeRecommendationWeights.normalize(input['recommendationWeights']),
      'recommendationDecisionLog': RecommendationDecisionLog.normalize(
          input['recommendationDecisionLog']),
      'recommendationDismissals': HomeRecommendationControls.normalize(
          input['recommendationDismissals']),
      'overdueDigest': input['overdueDigest'] != false,
      'overdueDigestHour': input['overdueDigestHour'] is int &&
              (input['overdueDigestHour'] as int) >= 0 &&
              (input['overdueDigestHour'] as int) <= 23
          ? input['overdueDigestHour']
          : 18,
      'overdueDigestMinute': input['overdueDigestMinute'] is int &&
              (input['overdueDigestMinute'] as int) >= 0 &&
              (input['overdueDigestMinute'] as int) <= 59
          ? input['overdueDigestMinute']
          : 0,
      'showActivity': input['showActivity'] != false,
      'compactCards': input['compactCards'] == true,
      'layoutSchemaVersion': 2,
      'dynamicCards': HomeDynamicCards.normalize(input['dynamicCards']),
      'studioCanvasLayouts':
          StudioFreeCanvas.normalize(input['studioCanvasLayouts']),
      'studioRevisions': StudioRevisionLog.normalize(input['studioRevisions']),
      'studioVersions': StudioDesignVersions.normalize(input['studioVersions']),
      // An untrusted local sync anchor is re-validated before any cloud merge.
      // Never export this metadata with the design or share it across accounts.
      'studioSyncAnchor': input['studioSyncAnchor'] is Map &&
              (input['studioSyncAnchor'] as Map)['design'] is String &&
              ((input['studioSyncAnchor'] as Map)['design'] as String).length <=
                  680000 &&
              (input['studioSyncAnchor'] as Map)['revision'] is int &&
              (input['studioSyncAnchor'] as Map)['ownerUid'] is String
          ? Map<String, dynamic>.from(input['studioSyncAnchor'] as Map)
          : <String, dynamic>{},
      'layoutCards': normalizedCards,
      'layoutProfiles': HomeLayout.normalizeProfiles(input['layoutProfiles']),
      'layoutDensity': HomeLayout.densityModes.contains(input['layoutDensity'])
          ? input['layoutDensity']
          : 'comfortable',
      'layoutColumns': input['layoutColumns'] is int &&
              (input['layoutColumns'] as int) >= 0 &&
              (input['layoutColumns'] as int) <= 4
          ? input['layoutColumns']
          : 0,
      'layoutGap': input['layoutGap'] is num &&
              (input['layoutGap'] as num) >= 4 &&
              (input['layoutGap'] as num) <= 30
          ? (input['layoutGap'] as num).toDouble()
          : 12.0,
      // Only text-based, inert custom cards: no code, URLs or remote content.
      // Typed, offline-only custom card templates; invalid data is discarded.
      'customCardKinds': {
        for (final e in (input['customCardKinds'] is Map
            ? (input['customCardKinds'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.customIds.contains(e.key) &&
              const ['note', 'checklist', 'metric', 'quote'].contains(e.value))
            e.key: e.value
      },
      'customCardContent': {
        for (final e in (input['customCardContent'] is Map
            ? (input['customCardContent'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.customIds.contains(e.key) &&
              e.value is String &&
              (e.value as String).length <= 1200)
            e.key: (e.value as String).trim()
      },
      'cardIcons': {
        for (final e in ((input['cardIcons'] is Map)
            ? (input['cardIcons'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-z_]{2,32}$').hasMatch(e.value as String))
            (e.key as String): e.value as String
      },
      'cardTitles': {
        for (final e in ((input['cardTitles'] is Map)
            ? (input['cardTitles'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              (e.value as String).trim().isNotEmpty &&
              (e.value as String).length <= 55)
            (e.key as String): (e.value as String).trim()
      },
      'cardStyles': {
        for (final e in ((input['cardStyles'] is Map)
            ? (input['cardStyles'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              HomeLayout.cardStyles.contains(e.value))
            (e.key as String): e.value as String
      },
      'savedLayouts': HomeLayout.normalizeSavedLayouts(input['savedLayouts']),
      'cardCorners': {
        for (final e in ((input['cardCorners'] is Map)
            ? (input['cardCorners'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 6 &&
              (e.value as num) <= 40)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardVisibilityRules': HomeCardVisibility.normalize(
          input['cardVisibilityRules'], HomeLayout.ids),
      'cardContextRules': {
        for (final e in (input['cardContextRules'] is Map
            ? (input['cardContextRules'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              const ['always', 'tasks', 'no_tasks', 'assessments']
                  .contains(e.value))
            e.key: e.value
      },
      'cardMinHeights': {
        for (final e in ((input['cardMinHeights'] is Map)
            ? (input['cardMinHeights'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 0 &&
              (e.value as num) <= 500)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardWidth': {
        for (final e in ((input['cardWidth'] is Map)
            ? (input['cardWidth'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              ['full', 'half'].contains(e.value))
            (e.key as String): e.value as String
      },
      'cardScale': {
        for (final e in ((input['cardScale'] is Map)
            ? (input['cardScale'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= .85 &&
              (e.value as num) <= 1.3)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardGradients': {
        for (final e in ((input['cardGradients'] is Map)
            ? (input['cardGradients'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 0 &&
              (e.value as num) <= 1)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardShadows': {
        for (final e in ((input['cardShadows'] is Map)
            ? (input['cardShadows'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 0 &&
              (e.value as num) <= 1)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardTextColors': {
        for (final e in ((input['cardTextColors'] is Map)
            ? (input['cardTextColors'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(e.value as String))
            (e.key as String): (e.value as String).toUpperCase()
      },
      'cardIconColors': {
        for (final e in ((input['cardIconColors'] is Map)
            ? (input['cardIconColors'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(e.value as String))
            (e.key as String): (e.value as String).toUpperCase()
      },
      'cardBorderColors': {
        for (final e in ((input['cardBorderColors'] is Map)
            ? (input['cardBorderColors'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(e.value as String))
            (e.key as String): (e.value as String).toUpperCase()
      },
      'cardGradientEnds': {
        for (final e in ((input['cardGradientEnds'] is Map)
            ? (input['cardGradientEnds'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(e.value as String))
            (e.key as String): (e.value as String).toUpperCase()
      },
      'cardOpacity': {
        for (final e in ((input['cardOpacity'] is Map)
            ? (input['cardOpacity'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 0.2 &&
              (e.value as num) <= 1)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardGradientAngles': {
        for (final e in ((input['cardGradientAngles'] is Map)
            ? (input['cardGradientAngles'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is num &&
              (e.value as num) >= 0 &&
              (e.value as num) <= 360)
            (e.key as String): (e.value as num).toDouble()
      },
      'cardColors': {
        for (final e in ((input['cardColors'] is Map)
            ? (input['cardColors'] as Map).entries
            : const <MapEntry<dynamic, dynamic>>[]))
          if (e.key is String &&
              HomeLayout.ids.contains(e.key) &&
              e.value is String &&
              RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(e.value as String))
            (e.key as String): (e.value as String).toUpperCase()
      },
    };
  }

  static String day(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  /// Human-readable local timestamp. Stored UTC values remain unchanged.
  static String localTimestamp(Object? raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '');
    if (value == null) return 'تاريخ غير متوفر';
    final local = value.toLocal();
    return '${day(local)}  ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  static DateTime? validDate(Object? raw) {
    if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
      return null;
    }
    final date = DateTime.tryParse(raw);
    if (date == null || day(date) != raw) return null;
    return date;
  }

  static List<Map<String, dynamic>> tasksForDay(
      List<Map<String, dynamic>> tasks, DateTime date) {
    final key = day(date);
    final result = tasks
        .where((e) => validDate(e['date']) != null && e['date'] == key)
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    result.sort((a, b) {
      final complete =
          (a['done'] == true ? 1 : 0).compareTo(b['done'] == true ? 1 : 0);
      return complete != 0
          ? complete
          : (a['title'] ?? '')
              .toString()
              .compareTo((b['title'] ?? '').toString());
    });
    return result;
  }

  static List<Map<String, dynamic>> urgent(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final today = day(now);
    final result = tasks
        .where((e) {
          final date = validDate(e['date']);
          return date != null &&
              e['done'] != true &&
              day(date).compareTo(today) < 0;
        })
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    result.sort((a, b) => a['date'].toString().compareTo(b['date'].toString()));
    return result;
  }

  static Map<String, int> dailyStats(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final today = tasksForDay(tasks, now);
    var completed = 0;
    var plannedMinutes = 0;
    var completedMinutes = 0;
    var plannedSeconds = 0;
    var completedSeconds = 0;
    for (final task in today) {
      final exactSeconds = StudyDuration.seconds(task);
      plannedMinutes += StudyDuration.roundedMinutes(exactSeconds);
      plannedSeconds += exactSeconds;
      if (task['done'] == true) {
        completed++;
        completedMinutes += StudyDuration.roundedMinutes(exactSeconds);
        completedSeconds += exactSeconds;
      }
    }
    plannedMinutes = StudyDuration.roundedMinutes(plannedSeconds);
    completedMinutes = StudyDuration.roundedMinutes(completedSeconds);
    return {
      'total': today.length,
      'completed': completed,
      'remaining': today.length - completed,
      'plannedMinutes': plannedMinutes,
      'completedMinutes': completedMinutes,
      'plannedSeconds': plannedSeconds,
      'completedSeconds': completedSeconds,
    };
  }

  static List<int> weeklyCompletions(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final midnight = DateTime(now.year, now.month, now.day);
    final monday = midnight.subtract(Duration(days: midnight.weekday - 1));
    final counts = List<int>.filled(7, 0);
    for (final task in tasks) {
      if (task['done'] != true) continue;
      final stamp = DateTime.tryParse(task['completedAt']?.toString() ?? '');
      if (stamp == null || stamp.isAfter(now)) continue;
      final local = stamp.toLocal();
      final date = DateTime(local.year, local.month, local.day);
      final index = date.difference(monday).inDays;
      if (index >= 0 && index < 7) counts[index]++;
    }
    return counts;
  }

  static List<Map<String, dynamic>> activity({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> assessments,
    List<Map<String, dynamic>> focus = const [],
    int limit = 30,
  }) {
    final entries = <Map<String, dynamic>>[];
    final titleById = {
      for (final node in nodes)
        node['id']?.toString(): node['title']?.toString() ?? 'عنصر تعليمي'
    };
    // 'timestamp' is when the record was written; 'practiceAt', when known,
    // is when the practice itself began (section_01_item_06). Only a focus
    // session knows it; other events say so rather than guess.
    void add(String type, String title, Object? when, String detail,
        {String? entityId, Object? practiceAt}) {
      final timestamp = DateTime.tryParse(when?.toString() ?? '');
      if (timestamp == null) return;
      final practice = DateTime.tryParse(practiceAt?.toString() ?? '');
      entries.add({
        'type': type,
        'title': title,
        'timestamp': timestamp.toIso8601String(),
        'detail': detail,
        'sortTime': timestamp.microsecondsSinceEpoch,
        if (entityId != null && entityId.isNotEmpty) 'entityId': entityId,
        if (practice != null && !practice.isAfter(timestamp))
          'practiceAt': practice.toIso8601String(),
      });
    }

    for (final task in tasks) {
      if (task['done'] == true) {
        add('task', task['title']?.toString() ?? 'مهمة دراسية',
            task['completedAt'], 'تسجيل إكمال مهمة',
            entityId: task['id']?.toString());
      }
    }
    for (final row in progress) {
      final id = row['id']?.toString();
      final name = titleById[id] ?? id ?? 'عنصر تعليمي';
      final status = row['status'];
      if (status == 1 || status == 2) {
        add('lesson', name, row['updatedAt'],
            status == 2 ? 'تسجيل إكمال عنصر تعليمي' : 'بدء دراسة عنصر تعليمي',
            entityId: id);
      }
    }
    for (final test in assessments) {
      final percent = test['percent'];
      add(
          'assessment',
          'تقييم ذاتي',
          test['completedAt'],
          percent is num && percent >= 0 && percent <= 100
              ? 'نتيجة تذكر ذاتي: ${percent.round()}%'
              : 'تقييم مسجل',
          entityId: test['id']?.toString());
    }
    for (final session in focus) {
      final seconds = session['seconds'];
      add(
          'focus',
          session['title']?.toString() ?? 'جلسة تركيز',
          session['endedAt'],
          'وقت مسجل: ${seconds is int ? (seconds / 60).toStringAsFixed(1) : '?'} دقيقة',
          entityId: session['id']?.toString(),
          practiceAt: session['startedAt']);
    }
    entries
        .sort((a, b) => (b['sortTime'] as int).compareTo(a['sortTime'] as int));
    return entries.take(limit < 0 ? 0 : limit).toList();
  }

  /// How long after the practice began its record was written, or null when
  /// the practice time is not known.
  static String? recordingGap(Map<String, dynamic> event) {
    final recorded = DateTime.tryParse(event['timestamp']?.toString() ?? '');
    final practised = DateTime.tryParse(event['practiceAt']?.toString() ?? '');
    if (recorded == null || practised == null || practised.isAfter(recorded)) {
      return null;
    }
    final minutes = recorded.difference(practised).inMinutes;
    if (minutes < 1) return 'سُجّل فور بدء الممارسة';
    if (minutes < 120) return 'سُجّل بعد بدء الممارسة بـ $minutes دقيقة';
    final hours = minutes ~/ 60;
    if (hours < 48) return 'سُجّل بعد بدء الممارسة بـ $hours ساعة';
    return 'سُجّل بعد بدء الممارسة بـ ${hours ~/ 24} يوم';
  }

  /// Rule-based priorities from the user's actual data, without remote AI.
  static List<Map<String, String>> recommendations({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> weakSubjects,
    required DateTime now,
    int limit = 8,
    int weakBelow = 60,
  }) {
    final rows = <Map<String, String>>[];
    final unique = <String>{};
    void add(String id, String type, String title, String reason) {
      if (id.isEmpty || !unique.add('$type::$id')) return;
      rows.add({'id': id, 'type': type, 'title': title, 'reason': reason});
    }

    for (final item in urgent(tasks, now)) {
      add(item['id']?.toString() ?? '', 'task',
          item['title']?.toString() ?? 'مهمة', 'موعد المهمة فات ولم تُنجز');
    }
    for (final item
        in tasksForDay(tasks, now).where((e) => e['done'] != true)) {
      add(item['id']?.toString() ?? '', 'task',
          item['title']?.toString() ?? 'مهمة', 'هذه المهمة مستحقة اليوم');
    }
    final progressById = {
      for (final row in progress) row['id']?.toString(): row['status']
    };
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      if (progressById[id] == 1) {
        add(id, 'lesson', node['title']?.toString() ?? 'درس',
            'بدأت هذا العنصر ولم تكمله');
      }
    }
    for (final subject in weakSubjects) {
      final percent = subject['percent'];
      if (percent is int && percent < weakBelow) {
        add(
            subject['subject']?.toString() ?? '',
            'assessment',
            subject['subject']?.toString() ?? 'مادة',
            'التذكر الذاتي للمادة $percent%؛ يُنصح بالمراجعة');
      }
    }
    return rows.take(limit < 0 ? 0 : limit).toList();
  }

  static List<Map<String, dynamic>> completeTask(
      List<Map<String, dynamic>> plan, String id, bool done, DateTime now) {
    final index = plan.indexWhere((e) => e['id']?.toString() == id);
    if (index < 0 || id.isEmpty) throw const FormatException('Task not found');
    final next = plan.map((e) => Map<String, dynamic>.from(e)).toList();
    final previous = next[index];
    next[index] = {...previous, 'done': done};
    if (done) {
      final prior =
          DateTime.tryParse(previous['completedAt']?.toString() ?? '');
      next[index]['completedAt'] = (prior ?? now).toIso8601String();
    } else {
      next[index].remove('completedAt');
    }
    return next;
  }

  static List<Map<String, dynamic>> rescheduleTask(
      List<Map<String, dynamic>> plan, String id, DateTime newDate) {
    final index = plan.indexWhere((e) => e['id']?.toString() == id);
    if (index < 0 || id.isEmpty) throw const FormatException('Task not found');
    final next = plan.map((e) => Map<String, dynamic>.from(e)).toList();
    next[index]['date'] = day(newDate);
    return next;
  }

  static List<Map<String, dynamic>> createQuickTask(
      List<Map<String, dynamic>> plan, String title, DateTime date, int minutes,
      {required String id}) {
    if (title.trim().isEmpty ||
        minutes < 1 ||
        minutes > 480 ||
        id.isEmpty ||
        plan.any((e) => e['id']?.toString() == id)) {
      throw const FormatException('Invalid quick task');
    }
    return [
      ...plan.map((e) => Map<String, dynamic>.from(e)),
      {
        'id': id,
        'nodeId': 'manual:$id',
        'title': title.trim(),
        'date': day(date),
        'minutes': minutes,
        'durationSeconds': minutes * 60,
        'done': false,
        'source': 'home_quick_task'
      },
    ];
  }
}
