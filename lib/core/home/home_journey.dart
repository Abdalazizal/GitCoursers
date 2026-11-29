import '../academy/academy_curriculum.dart';
import 'home_hub.dart';
import '../learning/study_plan.dart';
import '../learning/learning_graph.dart';
import 'home_intelligence.dart';
import '../learning/study_duration.dart';

/// One consented daily study journey; step completion does not silently
/// complete the linked plan task or lesson.
class HomeJourney {
  static const key = 'home_daily_journeys_v1';

  static Map<String, dynamic> draft(List<Map<String, dynamic>> ranked,
      {required int minutes,
      int? availableSeconds,
      String? goalId,
      String? planTaskId,
      String? learningNodeId,
      String? curriculumNodeId,
      required DateTime now}) {
    // Reject malformed links at the domain boundary, not only in the UI.
    for (final link in [goalId, planTaskId, learningNodeId, curriculumNodeId]) {
      if (link != null && (link.trim().isEmpty || link != link.trim())) {
        throw const FormatException('معرف الارتباط التعليمي غير صالح');
      }
    }
    final budget = availableSeconds ?? minutes * 60;
    if (budget < 300 || budget > 28800) {
      throw const FormatException(
          'ميزانية الرحلة يجب أن تكون بين خمس دقائق وثماني ساعات');
    }
    final blocks = HomeIntelligence.sessionPlan(ranked,
        availableMinutes: StudyDuration.roundedMinutes(budget),
        availableSeconds: budget);
    return <String, dynamic>{
      'id': 'journey_${now.microsecondsSinceEpoch}',
      'title': 'يومي الدراسي — ${HomeHub.day(now)}',
      'date': HomeHub.day(now),
      'createdAt': now.toUtc().toIso8601String(),
      if (goalId != null) 'goalId': goalId,
      if (planTaskId != null) 'planTaskId': planTaskId,
      if (learningNodeId != null) 'learningNodeId': learningNodeId,
      if (curriculumNodeId != null) 'curriculumNodeId': curriculumNodeId,
      'minutes': StudyDuration.roundedMinutes(budget),
      'durationSeconds': budget,
      'steps': [
        for (var i = 0; i < blocks.length; i++)
          <String, dynamic>{
            'id': 'step_${i + 1}',
            'title': blocks[i]['title'].toString(),
            'type': blocks[i]['type'].toString(),
            'sourceId': blocks[i]['id'].toString(),
            'reason':
                blocks[i]['reason']?.toString() ?? 'مقترح بناءً على الأولويات',
            'minutes': blocks[i]['blockMinutes'],
            'durationSeconds': blocks[i]['blockSeconds'],
            'done': false,
          }
      ],
    };
  }

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      if (row['id'] is! String ||
          (row['id'] as String).isEmpty ||
          !seen.add(row['id'] as String)) {
        errors.add('معرف رحلة مفقود أو مكرر');
      }
      if (row['title'] is! String || (row['title'] as String).trim().isEmpty) {
        errors.add('عنوان رحلة غير صالح');
      }
      if (row['planTaskId'] != null &&
          (row['planTaskId'] is! String ||
              (row['planTaskId'] as String).trim().isEmpty)) {
        errors.add('ربط الخطة غير صالح');
      }
      if (row['learningNodeId'] != null &&
          (row['learningNodeId'] is! String ||
              (row['learningNodeId'] as String).trim().isEmpty)) {
        errors.add('ربط المسار التعليمي غير صالح');
      }
      if (row['curriculumNodeId'] != null &&
          (row['curriculumNodeId'] is! String ||
              (row['curriculumNodeId'] as String).trim().isEmpty)) {
        errors.add('ربط البرنامج الأكاديمي غير صالح');
      }
      if (row['goalId'] != null &&
          (row['goalId'] is! String ||
              (row['goalId'] as String).trim().isEmpty)) {
        errors.add('ربط الهدف غير صالح');
      }
      if (HomeHub.validDate(row['date']) == null) {
        errors.add('تاريخ رحلة غير صالح');
      }
      if (DateTime.tryParse(row['createdAt']?.toString() ?? '') == null) {
        errors.add('وقت إنشاء غير صالح');
      }
      final minutes = row['minutes'];
      final journeySeconds = StudyDuration.seconds(row);
      if (minutes is! int ||
          journeySeconds < 300 ||
          journeySeconds > 28800 ||
          minutes != StudyDuration.roundedMinutes(journeySeconds)) {
        errors.add('وقت الرحلة غير صالح');
      }
      final steps = row['steps'];
      if (steps is! List || steps.length > 96) {
        errors.add('قائمة خطوات الرحلة غير صالحة');
        continue;
      }
      final stepIds = <String>{};
      var totalSeconds = 0;
      for (final raw in steps) {
        if (raw is! Map || raw.keys.any((key) => key is! String)) {
          errors.add('خطوة غير صالحة');
          continue;
        }
        // A legacy or corrupted record may contain non-string map keys.
        // Never cast such records before reporting a validation error.
        final step = Map<String, dynamic>.from(raw);
        final id = step['id'];
        final duration = step['minutes'];
        final seconds = StudyDuration.seconds(step);
        if (id is! String ||
            id.isEmpty ||
            !stepIds.add(id) ||
            raw['title'] is! String ||
            (raw['title'] as String).trim().isEmpty ||
            raw['sourceId'] is! String ||
            (raw['sourceId'] as String).isEmpty ||
            !['task', 'lesson', 'assessment'].contains(raw['type']) ||
            raw['done'] is! bool ||
            duration is! int ||
            seconds < 1 ||
            seconds > 28800 ||
            duration != StudyDuration.roundedMinutes(seconds)) {
          errors.add('بيانات خطوة غير صالحة');
        } else {
          totalSeconds += seconds;
        }
        if (step['completedAt'] != null &&
            DateTime.tryParse(step['completedAt'].toString()) == null) {
          errors.add('وقت إنجاز خطوة غير صالح');
        }
        if (step['done'] == false && step['completedAt'] != null) {
          errors.add('خطوة غير مكتملة تحمل وقت إنجاز');
        }
      }
      if (totalSeconds > journeySeconds) {
        errors.add('الخطوات تتجاوز الوقت المحدد');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> setStep(List<Map<String, dynamic>> current,
      String journeyId, String stepId, bool done, DateTime now) {
    // Validate persisted data before mutation: malformed steps must never
    // produce a runtime cast exception or be silently overwritten.
    final existingIssues = validate(current);
    if (existingIssues.isNotEmpty) throw FormatException(existingIssues.first);
    if (!current.any((row) => row['id'] == journeyId)) {
      throw const FormatException('Journey missing');
    }
    final updated = current.map((row) {
      if (row['id'] != journeyId) return Map<String, dynamic>.from(row);
      final raw = row['steps'] as List;
      if (!raw.any((s) => s is Map && s['id'] == stepId)) {
        throw const FormatException('Step missing');
      }
      return <String, dynamic>{
        ...row,
        'steps': [
          for (final item in raw)
            if (item is Map && item['id'] == stepId)
              <String, dynamic>{
                ...Map<String, dynamic>.from(item),
                'done': done,
                'completedAt': done
                    ? (item['completedAt'] ?? now.toUtc().toIso8601String())
                    : null
              }
            else
              Map<String, dynamic>.from(item as Map)
        ]
      };
    }).toList();
    final errors = validate(updated);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  /// Edit journey metadata without changing source tasks, lessons, or completed steps.
  /// A reduced budget is rejected when it cannot contain existing steps.
  static List<Map<String, dynamic>> updateDetails(
      List<Map<String, dynamic>> current, String id,
      {required String title, required int budgetSeconds, String? goalId}) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 140) {
      throw const FormatException('عنوان الرحلة يجب أن يكون بين 1 و140 حرفًا');
    }
    if (budgetSeconds < 300 || budgetSeconds > 28800) {
      throw const FormatException('ميزانية الرحلة بين خمس دقائق وثماني ساعات');
    }
    final existingIssues = validate(current);
    if (existingIssues.isNotEmpty) throw FormatException(existingIssues.first);
    if (!current.any((row) => row['id'] == id)) {
      throw const FormatException('الرحلة غير موجودة');
    }
    final next = [
      for (final row in current)
        if (row['id'] == id)
          <String, dynamic>{
            ...row,
            'title': cleanTitle,
            if (goalId != null) 'goalId': goalId,
            'minutes': StudyDuration.roundedMinutes(budgetSeconds),
            'durationSeconds': budgetSeconds,
          }
        else
          Map<String, dynamic>.from(row)
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Change the goal link without modifying completed steps or study sources.
  /// Passing null unlinks the goal; callers validate the selected goal exists.
  static List<Map<String, dynamic>> linkGoal(
      List<Map<String, dynamic>> current, String journeyId, String? goalId) {
    if (goalId != null && (goalId.trim().isEmpty || goalId != goalId.trim())) {
      throw const FormatException('معرف الهدف غير صالح');
    }
    if (!current.any((row) => row['id'] == journeyId)) {
      throw const FormatException('الرحلة غير موجودة');
    }
    final next = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] == journeyId)
          <String, dynamic>{
            for (final entry in row.entries)
              if (entry.key != 'goalId') entry.key: entry.value,
            if (goalId != null) 'goalId': goalId,
          }
        else
          Map<String, dynamic>.from(row),
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Explicit link to an existing study-plan task. The source task is never
  /// mutated, and a missing or invalid task is rejected before saving.
  static List<Map<String, dynamic>> linkPlanTask(
      List<Map<String, dynamic>> current,
      String journeyId,
      String? taskId,
      List<Map<String, dynamic>> tasks) {
    if (StudyPlan.validate(tasks).isNotEmpty) {
      throw const FormatException('بيانات الخطة الدراسية غير صالحة');
    }
    if (!current.any((row) => row['id'] == journeyId)) {
      throw const FormatException('الرحلة غير موجودة');
    }
    if (taskId != null && !tasks.any((row) => row['id'] == taskId)) {
      throw const FormatException('مهمة الخطة غير موجودة');
    }
    final next = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] == journeyId)
          <String, dynamic>{
            for (final entry in row.entries)
              if (entry.key != 'planTaskId') entry.key: entry.value,
            if (taskId != null) 'planTaskId': taskId,
          }
        else
          Map<String, dynamic>.from(row),
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Explicit optional link to an independently authored academy curriculum
  /// program, track, course or unit. Does not modify the curriculum or steps.
  static List<Map<String, dynamic>> linkCurriculumNode(
      List<Map<String, dynamic>> current,
      String journeyId,
      String? nodeId,
      List<Map<String, dynamic>> nodes) {
    if (AcademyCurriculum.validateNodes(nodes).isNotEmpty) {
      throw const FormatException('بيانات البرامج الأكاديمية غير صالحة');
    }
    if (!current.any((row) => row['id'] == journeyId)) {
      throw const FormatException('الرحلة غير موجودة');
    }
    if (nodeId != null &&
        !nodes.any((node) =>
            node['id'] == nodeId &&
            node['archived'] != true &&
            const ['track', 'program', 'course', 'unit']
                .contains(node['type']))) {
      throw const FormatException('البرنامج الأكاديمي غير موجود');
    }
    final next = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] == journeyId)
          <String, dynamic>{
            for (final entry in row.entries)
              if (entry.key != 'curriculumNodeId') entry.key: entry.value,
            if (nodeId != null) 'curriculumNodeId': nodeId,
          }
        else
          Map<String, dynamic>.from(row),
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Link a journey to an existing learning graph path/course/module.
  /// The graph is read-only and historical journey steps are preserved.
  static List<Map<String, dynamic>> linkLearningNode(
      List<Map<String, dynamic>> current,
      String journeyId,
      String? nodeId,
      List<Map<String, dynamic>> nodes) {
    if (LearningGraph.validate(nodes).isNotEmpty) {
      throw const FormatException('بيانات المسارات التعليمية غير صالحة');
    }
    if (!current.any((row) => row['id'] == journeyId)) {
      throw const FormatException('الرحلة غير موجودة');
    }
    if (nodeId != null &&
        !nodes.any((node) =>
            node['id'] == nodeId &&
            node['level'] is int &&
            const [2, 3, 4, 5].contains(node['level']))) {
      throw const FormatException(
          'المسار أو الدورة أو الوحدة أو الدرس غير موجود');
    }
    final next = <Map<String, dynamic>>[
      for (final row in current)
        if (row['id'] == journeyId)
          <String, dynamic>{
            for (final entry in row.entries)
              if (entry.key != 'learningNodeId') entry.key: entry.value,
            if (nodeId != null) 'learningNodeId': nodeId,
          }
        else
          Map<String, dynamic>.from(row),
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Remove only the selected generated journey, preserving original study records.
  static List<Map<String, dynamic>> delete(
      List<Map<String, dynamic>> current, String id) {
    if (!current.any((row) => row['id'] == id)) {
      throw const FormatException('Journey missing');
    }
    final next = [
      for (final row in current)
        if (row['id'] != id) Map<String, dynamic>.from(row)
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static int doneCount(Map<String, dynamic> journey) =>
      (journey['steps'] as List)
          .where((row) => row is Map && row['done'] == true)
          .length;
}
