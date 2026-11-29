import '../academy/academy_curriculum.dart';
import '../learning/assessment_engine.dart';
import '../learning/learning_graph.dart';
import '../learning/lesson_progress.dart';
import '../learning/study_plan.dart';
import '../learning/study_planner.dart';
import 'home_alerts.dart';
import 'home_event_log.dart';
import 'home_focus.dart';
import 'home_goals.dart';
import 'home_hub.dart';
import 'home_journey.dart';
import 'home_resume.dart';

/// Read-only health checks. A failed collection is not deleted or repaired.
class HomeDoctor {
  static const keys = <String>[
    AcademyCurriculum.nodesKey,
    StudyPlan.key,
    StudyPlanner.sessionsKey,
    LearningGraph.key,
    LessonProgress.key,
    AssessmentEngine.historyKey,
    HomeFocus.historyKey,
    HomeFocus.activeKey,
    HomeAlerts.key,
    HomeEventLog.key,
    HomeHub.settingsKey,
    HomeGoals.key,
    HomeResume.key,
    HomeJourney.key,
  ];

  static List<Map<String, String>> inspect(
      Map<String, List<Map<String, dynamic>>> sources,
      {Map<String, String> readErrors = const {}}) {
    final results = <Map<String, String>>[];
    for (final key in keys) {
      if (readErrors.containsKey(key)) {
        results.add({
          'key': key,
          'severity': 'error',
          'title': key,
          'detail': 'تعذرت القراءة؛ لم تتغير البيانات. ${readErrors[key]}'
        });
        continue;
      }
      final rows = sources[key] ?? <Map<String, dynamic>>[];
      List<String> issues = [];
      switch (key) {
        case AcademyCurriculum.nodesKey:
          issues = AcademyCurriculum.validateNodes(rows);
          break;
        case StudyPlan.key:
          issues = StudyPlan.validate(rows);
          break;
        case StudyPlanner.sessionsKey:
          issues = rows
              .where((r) => !StudyPlanner.validSession(r))
              .map((_) => 'جلسة تقويم غير صالحة')
              .toList();
          break;
        case LearningGraph.key:
          issues = LearningGraph.validate(rows);
          break;
        case LessonProgress.key:
          issues = LessonProgress.validate(rows);
          break;
        case HomeFocus.historyKey:
          issues = HomeFocus.validateHistory(rows);
          break;
        case HomeFocus.activeKey:
          issues = HomeFocus.validateActive(rows);
          break;
        case HomeAlerts.key:
          issues = HomeAlerts.validateSnoozes(rows);
          break;
        case HomeEventLog.key:
          issues = HomeEventLog.validate(rows);
          break;
        case HomeGoals.key:
          issues = HomeGoals.validate(rows);
          break;
        case HomeResume.key:
          issues = HomeResume.validate(rows);
          break;
        case HomeJourney.key:
          issues = HomeJourney.validate(rows);
          break;
        case AssessmentEngine.historyKey:
          final seen = <String>{};
          for (final r in rows) {
            final id = r['id'];
            final total = r['total'];
            final correct = r['correct'];
            final percent = r['percent'];
            if (id is! String ||
                id.isEmpty ||
                !seen.add(id) ||
                DateTime.tryParse(r['completedAt']?.toString() ?? '') == null ||
                total is! int ||
                total <= 0 ||
                correct is! int ||
                correct < 0 ||
                correct > total ||
                percent is! num ||
                percent < 0 ||
                percent > 100) {
              issues.add('سجل تقييم ذاتي غير صالح');
            }
          }
          break;
        case HomeHub.settingsKey:
          if (rows.length > 1 ||
              rows.any((e) => e['id'] != 'home_preferences')) {
            issues = ['تفضيلات الرئيسية غير صالحة'];
          }
          break;
        default: // Other collections are checked by their dedicated screens.
      }
      results.add({
        'key': key,
        'severity': issues.isEmpty ? 'ok' : 'error',
        'title': key,
        'detail': issues.isEmpty
            ? '${rows.length} سجل — فحص البنية سليم'
            : '${issues.length} ملاحظات — ${issues.first}'
      });
    }
    // Check a meaningful referential relationship without assuming every
    // independent calendar session must originate from the study plan.
    if (!readErrors.containsKey(StudyPlan.key) &&
        !readErrors.containsKey(StudyPlanner.sessionsKey)) {
      final tasks = <String>{
        for (final row in sources[StudyPlan.key] ?? <Map<String, dynamic>>[])
          if (row['id'] is String) row['id'] as String,
      };
      final missing =
          (sources[StudyPlanner.sessionsKey] ?? <Map<String, dynamic>>[])
              .where((row) =>
                  row['sourcePlanId'] is String &&
                  (row['sourcePlanId'] as String).isNotEmpty &&
                  !tasks.contains(row['sourcePlanId']))
              .length;
      if (missing > 0) {
        results.add({
          'key': 'calendar_links',
          'severity': 'warning',
          'title': 'روابط الخطة بالتقويم',
          'detail':
              '$missing جلسة تشير إلى مهمة غير موجودة؛ لا تُحذف الجلسات تلقائياً.'
        });
      }
    }
    // Read-only cross-module integrity: a deleted goal must not silently
    // produce progress in an unrelated goal. Historical journeys are retained.
    if (!readErrors.containsKey(HomeGoals.key) &&
        !readErrors.containsKey(HomeJourney.key)) {
      final goalIds = <String>{
        for (final row in sources[HomeGoals.key] ?? <Map<String, dynamic>>[])
          if (row['id'] is String) row['id'] as String,
      };
      final orphanJourneys =
          (sources[HomeJourney.key] ?? <Map<String, dynamic>>[])
              .where((row) =>
                  row['goalId'] is String && !goalIds.contains(row['goalId']))
              .length;
      if (orphanJourneys > 0) {
        results.add({
          'key': 'goal_journey_links',
          'severity': 'warning',
          'title': 'ارتباط الأهداف بالرحلات',
          'detail':
              '$orphanJourneys رحلة مرتبطة بهدف محذوف أو غير موجود؛ يمكن تعديل الارتباط دون حذف الرحلة.',
        });
      } else {
        results.add({
          'key': 'goal_journey_links',
          'severity': 'ok',
          'title': 'ارتباط الأهداف بالرحلات',
          'detail': 'لا توجد روابط رحلات إلى أهداف مفقودة.',
        });
      }
    }
    if (!readErrors.containsKey(StudyPlan.key) &&
        !readErrors.containsKey(HomeJourney.key)) {
      final taskIds = <String>{
        for (final task in sources[StudyPlan.key] ?? <Map<String, dynamic>>[])
          if (task['id'] is String) task['id'] as String,
      };
      final missingPlanLinks =
          (sources[HomeJourney.key] ?? <Map<String, dynamic>>[])
              .where((row) =>
                  row['planTaskId'] is String &&
                  !taskIds.contains(row['planTaskId']))
              .length;
      results.add({
        'key': 'journey_plan_links',
        'severity': missingPlanLinks == 0 ? 'ok' : 'warning',
        'title': 'ارتباط الرحلات بالخطط الدراسية',
        'detail': missingPlanLinks == 0
            ? 'روابط الرحلات بمهام الخطط سليمة بنيوياً.'
            : '$missingPlanLinks رحلة تشير إلى مهمة خطة غير موجودة؛ لم تُعدل البيانات.',
      });
    }
    // A link to a graph node is valid only while that node exists and
    // remains a path, course, module, or educational specialization.
    if (!readErrors.containsKey(LearningGraph.key) &&
        !readErrors.containsKey(HomeJourney.key)) {
      final eligible = <String>{
        for (final node
            in sources[LearningGraph.key] ?? <Map<String, dynamic>>[])
          if (node['id'] is String &&
              node['level'] is int &&
              const [2, 3, 4, 5].contains(node['level']))
            node['id'] as String,
      };
      final broken = (sources[HomeJourney.key] ?? <Map<String, dynamic>>[])
          .where((row) =>
              row['learningNodeId'] is String &&
              !eligible.contains(row['learningNodeId']))
          .length;
      results.add({
        'key': 'journey_learning_links',
        'severity': broken == 0 ? 'ok' : 'warning',
        'title': 'ارتباط الرحلات بالمسارات والدورات',
        'detail': broken == 0
            ? 'روابط المسارات والدورات والوحدات سليمة.'
            : '$broken رحلة تشير إلى مصدر تعليمي مفقود أو تغير نوعه؛ لم تُعدل البيانات.'
      });
    }
    if (![AcademyCurriculum.nodesKey, HomeJourney.key]
        .any(readErrors.containsKey)) {
      final eligible = <String>{
        for (final node
            in sources[AcademyCurriculum.nodesKey] ?? <Map<String, dynamic>>[])
          if (node['id'] is String &&
              node['archived'] != true &&
              const ['track', 'program', 'course', 'unit']
                  .contains(node['type']))
            node['id'] as String,
      };
      final broken = (sources[HomeJourney.key] ?? <Map<String, dynamic>>[])
          .where((row) =>
              row['curriculumNodeId'] is String &&
              !eligible.contains(row['curriculumNodeId']))
          .length;
      results.add({
        'key': 'journey_curriculum_links',
        'severity': broken == 0 ? 'ok' : 'warning',
        'title': 'ارتباط الرحلات ببرامج الأكاديمية المستقلة',
        'detail': broken == 0
            ? 'ارتباطات البرامج الأكاديمية سليمة بنيوياً.'
            : '$broken رحلة تشير إلى برنامج أكاديمي مفقود أو مؤرشف؛ لم تُعدل البيانات.'
      });
    }
    // Verify explicitly typed journey steps against authoritative sources.
    // An assessment step can reference a historical result, so it is not
    // treated as a graph node or a plan task.
    if (![HomeJourney.key, StudyPlan.key, LearningGraph.key]
        .any(readErrors.containsKey)) {
      final tasks = <String>{
        for (final row in sources[StudyPlan.key] ?? <Map<String, dynamic>>[])
          if (row['id'] is String) row['id'] as String,
      };
      final lessons = <String>{
        for (final row
            in sources[LearningGraph.key] ?? <Map<String, dynamic>>[])
          if (row['level'] == 5 && row['id'] is String) row['id'] as String,
      };
      var missingTasks = 0;
      var missingLessons = 0;
      for (final journey
          in sources[HomeJourney.key] ?? <Map<String, dynamic>>[]) {
        final steps = journey['steps'];
        if (steps is! List) continue;
        for (final step in steps) {
          if (step is! Map || step['sourceId'] is! String) continue;
          if (step['type'] == 'task' && !tasks.contains(step['sourceId'])) {
            missingTasks++;
          }
          if (step['type'] == 'lesson' && !lessons.contains(step['sourceId'])) {
            missingLessons++;
          }
        }
      }
      results.add({
        'key': 'journey_step_sources',
        'severity': missingTasks + missingLessons == 0 ? 'ok' : 'warning',
        'title': 'مصادر خطوات الرحلات',
        'detail': missingTasks + missingLessons == 0
            ? 'خطوات المهام والدروس تشير إلى مصادر موجودة.'
            : '$missingTasks خطوة مهمة و$missingLessons خطوة درس تشير إلى مصادر مفقودة؛ السجل التاريخي محفوظ.',
      });
    }
    // Only lesson checkpoints have an authoritative matching graph node.
    // Books, local PDFs, and notes may be external and are not falsely
    // flagged as missing merely because absent from the curriculum graph.
    if (!readErrors.containsKey(LearningGraph.key) &&
        !readErrors.containsKey(HomeResume.key)) {
      final lessonIds = <String>{
        for (final node
            in sources[LearningGraph.key] ?? <Map<String, dynamic>>[])
          if (node['id'] is String && node['level'] == 5) node['id'] as String,
      };
      final missingLessons = (sources[HomeResume.key] ??
              <Map<String, dynamic>>[])
          .where((row) =>
              row['kind'] == 'lesson' && !lessonIds.contains(row['contentId']))
          .length;
      results.add({
        'key': 'resume_lesson_links',
        'severity': missingLessons == 0 ? 'ok' : 'warning',
        'title': 'ارتباط نقاط المتابعة بالدروس',
        'detail': missingLessons == 0
            ? 'لا توجد نقاط متابعة لدروس مفقودة.'
            : '$missingLessons نقطة متابعة تشير إلى درس غير موجود في مخطط التعلم.'
      });
    }
    if (!readErrors.containsKey(HomeResume.key)) {
      final bookmarks = sources[HomeResume.key] ?? <Map<String, dynamic>>[];
      final byKind = <String, int>{};
      for (final row in bookmarks) {
        final kind = row['kind']?.toString() ?? 'غير محدد';
        byKind[kind] = (byKind[kind] ?? 0) + 1;
      }
      results.add({
        'key': 'resume_summary',
        'severity': 'ok',
        'title': 'تغطية نقاط متابعة المحتوى',
        'detail':
            '${bookmarks.length} نقطة متابعة عبر ${byKind.length} أنواع محتوى؛ فحص بنيوي فقط وليس تحققًا من وجود الملفات الخارجية.',
      });
    }
    // Cross-tool overview is derived from the same persisted records. It is
    // read-only and does not equate journey completion with plan completion.
    if (![HomeGoals.key, HomeJourney.key, HomeResume.key, StudyPlan.key]
        .any(readErrors.containsKey)) {
      final goals = sources[HomeGoals.key] ?? <Map<String, dynamic>>[];
      final journeys = sources[HomeJourney.key] ?? <Map<String, dynamic>>[];
      final bookmarks = sources[HomeResume.key] ?? <Map<String, dynamic>>[];
      final plan = sources[StudyPlan.key] ?? <Map<String, dynamic>>[];
      var finishedSteps = 0;
      var linkedToGoal = 0;
      var linkedToPlan = 0;
      for (final journey in journeys) {
        if (journey['goalId'] is String) linkedToGoal++;
        if (journey['planTaskId'] is String) linkedToPlan++;
        final steps = journey['steps'];
        if (steps is List) {
          finishedSteps += steps
              .where((step) =>
                  step is Map &&
                  step['done'] == true &&
                  step['completedAt'] != null)
              .length;
        }
      }
      results.add({
        'key': 'educational_tools_overview',
        'severity': 'ok',
        'title': 'ترابط الأدوات التعليمية الأربع',
        'detail': '${goals.length} هدف • ${journeys.length} رحلة '
            '($linkedToGoal مرتبطة بهدف، $linkedToPlan مرتبطة بمهمة خطة) '
            '• $finishedSteps خطوة موثقة • ${plan.length} مهمة خطة '
            '• ${bookmarks.length} نقطة متابعة. هذه أعداد مستقلة وليست مجموع إنجاز واحد.',
      });
    }
    return results;
  }
}
