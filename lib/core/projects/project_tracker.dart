import '../export/safe_csv.dart';
import 'dart:convert';
import '../catalog/section_records.dart';
import 'project_workflow.dart';

/// Offline project and task domain with real dependency ordering.
/// Assignees are labels only; this is not remote collaboration or RBAC.
class ProjectTracker {
  static const projectsKey = 'project_tracker_projects_v1';
  static const tasksKey = 'project_tracker_tasks_v1';
  static const maxProjects = 1000;
  static const maxTasks = 20000;
  static const statuses = <String, String>{
    'planned': 'تخطيط',
    'active': 'جارٍ',
    'paused': 'متوقف مؤقتاً',
    'completed': 'مكتمل',
  };
  static const taskStatuses = <String, String>{
    'todo': 'للعمل',
    'doing': 'قيد التنفيذ',
    'review': 'للمراجعة',
    'done': 'منجز',
  };
  static const priorities = <String, String>{
    'low': 'منخفضة',
    'normal': 'عادية',
    'high': 'عالية',
    'urgent': 'عاجلة',
  };

  static String _now(DateTime? t) =>
      (t ?? DateTime.now()).toUtc().toIso8601String();
  static bool _timestamp(dynamic s) =>
      s is String && DateTime.tryParse(s)?.isUtc == true;
  static bool _deadline(dynamic s) => s == null || _timestamp(s);

  static Map<String, dynamic> createProject(
      {required String id,
      required String title,
      String description = '',
      String priority = 'normal',
      DateTime? deadline,
      DateTime? now}) {
    final time = _now(now);
    final item = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority,
      'status': 'planned',
      'dueUtc': deadline?.toUtc().toIso8601String(),
      'archived': false,
      'createdAt': time,
      'updatedAt': time,
    };
    final issues = validateProjects([item]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return item;
  }

  static Map<String, dynamic> editProject(Map<String, dynamic> old,
      {required String title,
      required String description,
      required String priority,
      DateTime? deadline,
      DateTime? now}) {
    final next = <String, dynamic>{
      ...old,
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority,
      'dueUtc': deadline?.toUtc().toIso8601String(),
      'updatedAt': _now(now)
    };
    final issues = validateProjects([next]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static Map<String, dynamic> setProjectStatus(
      Map<String, dynamic> old, String status, List<Map<String, dynamic>> tasks,
      {DateTime? now}) {
    if (!statuses.containsKey(status)) {
      throw const FormatException('حالة المشروع غير صالحة');
    }
    if (status == 'completed') {
      final related = tasks.where((t) => t['projectId'] == old['id']).toList();
      if (related.isEmpty || related.any((t) => t['status'] != 'done')) {
        throw StateError('لا يمكن إنهاء مشروع مع مهام غير منجزة أو دون مهام');
      }
    }
    final updated = <String, dynamic>{
      ...old,
      'status': status,
      'updatedAt': _now(now)
    };
    final issues = validateAll(
        [updated], tasks.where((t) => t['projectId'] == old['id']).toList());
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  static Map<String, dynamic> archiveProject(Map<String, dynamic> old,
          {DateTime? now}) =>
      <String, dynamic>{
        ...old,
        'archived': old['archived'] != true,
        'updatedAt': _now(now)
      };

  static Map<String, dynamic> createTask(
      {required String id,
      required String projectId,
      required String title,
      String description = '',
      String priority = 'normal',
      String assignee = '',
      String evidence = '',
      List<String> dependsOn = const [],
      DateTime? deadline,
      DateTime? now}) {
    final time = _now(now);
    final task = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'projectId': projectId,
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority,
      'assignee': assignee.trim(),
      'evidence': evidence.trim(),
      'dependsOn': dependsOn,
      'status': 'todo',
      'dueUtc': deadline?.toUtc().toIso8601String(),
      'createdAt': time,
      'updatedAt': time
    };
    final errors = validateTasks([task]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return task;
  }

  static Map<String, dynamic> editTask(Map<String, dynamic> old,
      {required String title,
      required String description,
      required String priority,
      required String assignee,
      required String evidence,
      required List<String> dependsOn,
      DateTime? deadline,
      DateTime? now}) {
    final updated = <String, dynamic>{
      ...old,
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority,
      'assignee': assignee.trim(),
      'evidence': evidence.trim(),
      'dependsOn': dependsOn.toList(),
      'dueUtc': deadline?.toUtc().toIso8601String(),
      'updatedAt': _now(now)
    };
    final issues = validateTasks([updated]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  static List<String> unmetDependencies(
      Map<String, dynamic> task, List<Map<String, dynamic>> all) {
    final index = {for (final row in all) row['id']: row};
    return (task['dependsOn'] as List)
        .cast<String>()
        .where((id) => index[id]?['status'] != 'done')
        .toList();
  }

  static Map<String, dynamic> changeTaskStatus(
      Map<String, dynamic> task, String status, List<Map<String, dynamic>> all,
      {DateTime? now}) {
    if (!taskStatuses.containsKey(status)) {
      throw const FormatException('حالة مهمة غير معروفة');
    }
    if (status == 'done' && unmetDependencies(task, all).isNotEmpty) {
      throw StateError('يجب إنجاز المتطلبات السابقة قبل إنهاء المهمة');
    }
    // Never silently invalidate another already-completed task by reopening a
    // dependency. Explicitly block and let the user review affected work.
    if (task['status'] == 'done' &&
        status != 'done' &&
        all.any((other) =>
            other['status'] == 'done' &&
            (other['dependsOn'] as List).contains(task['id']))) {
      throw StateError('تعتمد مهمة منجزة على هذه المهمة؛ أعد مراجعتها أولاً');
    }
    return <String, dynamic>{...task, 'status': status, 'updatedAt': _now(now)};
  }

  static List<String> validateProjects(List<Map<String, dynamic>> projects) {
    if (projects.length > maxProjects) return ['تجاوز الحد المسموح للمشاريع'];
    final errors = <String>[];
    final known = <String>{};
    for (final project in projects) {
      final id = project['id'];
      if (id is! String || id.isEmpty || id.length > 120 || !known.add(id)) {
        errors.add('معرّف مشروع مفقود أو مكرر');
        continue;
      }
      if (project['schemaVersion'] != 1 ||
          project['title'] is! String ||
          (project['title'] as String).trim().isEmpty ||
          (project['title'] as String).length > 200) {
        errors.add('بيانات مشروع غير صالحة: $id');
      }
      if (project['description'] is! String ||
          (project['description'] as String).length > 5000 ||
          !priorities.containsKey(project['priority']) ||
          !statuses.containsKey(project['status']) ||
          project['archived'] is! bool ||
          !_deadline(project['dueUtc']) ||
          !_timestamp(project['createdAt']) ||
          !_timestamp(project['updatedAt'])) {
        errors.add('حقول مشروع غير صالحة: $id');
      }
    }
    return errors;
  }

  static List<String> validateTasks(List<Map<String, dynamic>> tasks) {
    if (tasks.length > maxTasks) return ['تجاوز العدد الأقصى للمهام'];
    final errors = <String>[];
    final known = <String>{};
    for (final task in tasks) {
      final id = task['id'];
      if (id is! String || id.isEmpty || id.length > 120 || !known.add(id)) {
        errors.add('معرّف مهمة مفقود أو مكرر');
        continue;
      }
      if (task['schemaVersion'] != 1 ||
          task['projectId'] is! String ||
          (task['projectId'] as String).isEmpty ||
          task['title'] is! String ||
          (task['title'] as String).trim().isEmpty ||
          (task['title'] as String).length > 200) {
        errors.add('بيانات مهمة غير صالحة: $id');
      }
      if (task['description'] is! String ||
          (task['description'] as String).length > 5000 ||
          task['assignee'] is! String ||
          (task['assignee'] as String).length > 120 ||
          task['evidence'] is! String ||
          (task['evidence'] as String).length > 3000 ||
          !priorities.containsKey(task['priority']) ||
          !taskStatuses.containsKey(task['status']) ||
          !_deadline(task['dueUtc']) ||
          !_timestamp(task['createdAt']) ||
          !_timestamp(task['updatedAt'])) {
        errors.add('حقول مهمة غير صالحة: $id');
      }
      final dependencies = task['dependsOn'];
      if (dependencies is! List ||
          dependencies.length > 100 ||
          dependencies.any((e) => e is! String || e.isEmpty) ||
          dependencies.toSet().length != dependencies.length ||
          dependencies.contains(id)) {
        errors.add('اعتماديات مهمة غير صالحة: $id');
      }
    }
    return errors;
  }

  static List<String> validateAll(
      List<Map<String, dynamic>> projects, List<Map<String, dynamic>> tasks) {
    final errors = <String>[
      ...validateProjects(projects),
      ...validateTasks(tasks),
      for (final p in projects) ...ProjectWorkflow.validateWorkflow(p),
    ];
    if (errors.isNotEmpty) return errors;
    final projectIndex = {for (final p in projects) p['id']: p};
    final taskIndex = {for (final t in tasks) t['id']: t};
    for (final task in tasks) {
      final p = projectIndex[task['projectId']];
      if (p == null) errors.add('مهمة دون مشروع: ${task['id']}');
      for (final dep in (task['dependsOn'] as List).cast<String>()) {
        if (!taskIndex.containsKey(dep) ||
            taskIndex[dep]!['projectId'] != task['projectId']) {
          errors.add('اعتماد خارج المشروع أو غير موجود: ${task['id']}');
        }
        if (task['status'] == 'done' && taskIndex[dep]?['status'] != 'done') {
          errors.add('مهمة منجزة قبل متطلبها: ${task['id']}');
        }
      }
    }
    for (final p in projects) {
      if (p['status'] == 'completed') {
        final relevant = tasks.where((t) => t['projectId'] == p['id']).toList();
        if (relevant.isEmpty || relevant.any((t) => t['status'] != 'done')) {
          errors.add('مشروع مكتمل دون اكتمال جميع مهامه: ${p['id']}');
        }
      }
    }
    // Each task belongs to one project, so a single DFS detects all cycles.
    final state = <String, int>{};
    bool walk(String id) {
      if (state[id] == 1) return false;
      if (state[id] == 2) return true;
      state[id] = 1;
      final row = taskIndex[id];
      if (row != null) {
        for (final dep in (row['dependsOn'] as List).cast<String>()) {
          if (taskIndex.containsKey(dep) && !walk(dep)) return false;
        }
      }
      state[id] = 2;
      return true;
    }

    for (final id in taskIndex.keys) {
      if (!walk(id)) {
        errors.add('حلقة اعتماديات بين المهام');
        break;
      }
    }
    return errors;
  }

  static Map<String, int> summary(
      Map<String, dynamic> project, List<Map<String, dynamic>> tasks,
      {DateTime? now}) {
    final related =
        tasks.where((e) => e['projectId'] == project['id']).toList();
    final today = (now ?? DateTime.now()).toUtc();
    final done = related.where((e) => e['status'] == 'done').length;
    return {
      'total': related.length,
      'done': done,
      'review': related.where((e) => e['status'] == 'review').length,
      'blocked': related
          .where((e) =>
              e['status'] != 'done' && unmetDependencies(e, tasks).isNotEmpty)
          .length,
      'overdue': related.where((e) {
        final deadline = DateTime.tryParse(e['dueUtc']?.toString() ?? '');
        return deadline != null &&
            deadline.isBefore(today) &&
            e['status'] != 'done';
      }).length,
      'percent': related.isEmpty ? 0 : (100 * done / related.length).round()
    };
  }

  static List<Map<String, dynamic>> searchProjects(
      List<Map<String, dynamic>> projects,
      {String query = '',
      bool archived = false}) {
    final q = SectionRecords.normalized(query);
    return projects
        .where((e) =>
            e['archived'] == archived &&
            SectionRecords.normalized('${e['title']} ${e['description']}')
                .contains(q))
        .toList()
      ..sort((a, b) =>
          (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
  }

  static String toCsv(
      List<Map<String, dynamic>> projects, List<Map<String, dynamic>> tasks) {
    final issues = validateAll(projects, tasks);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    // Spreadsheet programs may treat quoted cells starting with these
    // characters as formulas. Prefix them with a literal apostrophe.
    String csv(String raw) => SafeCsv.cell(raw);
    final rows = <String>[
      '"projectId","project","status","total","done","percent"'
    ];
    for (final p in projects) {
      final summaryRow = summary(p, tasks);
      rows.add([
        p['id'],
        p['title'],
        p['status'],
        summaryRow['total'],
        summaryRow['done'],
        summaryRow['percent']
      ].map((v) => csv(v.toString())).join(','));
    }
    return '\uFEFF${rows.join('\r\n')}\r\n';
  }

  static String exportJson(
      List<Map<String, dynamic>> projects, List<Map<String, dynamic>> tasks) {
    final issues = validateAll(projects, tasks);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return jsonEncode({
      'format': 'smart_horizons_projects_v1',
      'projects': projects,
      'tasks': tasks
    });
  }
}
