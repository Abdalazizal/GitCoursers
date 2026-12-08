import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../core/projects/project_tracker.dart';
import '../../core/projects/project_schedule.dart';
import '../../core/projects/project_workflow.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Where a menu entry points inside the project board.
enum ProjectFocus { team, submissions, peerReview, supervisorReview, showcase }

/// Device-local project board; assignee labels are NOT real team permissions.
class ProjectTrackerScreen extends StatefulWidget {
  const ProjectTrackerScreen(
      {super.key, required this.store, this.initialTab = 0, this.focus});
  final LocalStore store;
  final int initialTab;

  /// Opens the board with a short guide to that part of the project card;
  /// [ProjectFocus.showcase] opens the gallery of published projects.
  final ProjectFocus? focus;
  @override
  State<ProjectTrackerScreen> createState() => _ProjectTrackerScreenState();
}

class _ProjectTrackerScreenState extends State<ProjectTrackerScreen> {
  List<Map<String, dynamic>> projects = [], tasks = [];
  String? projectsRaw, tasksRaw, loadError, selectedProject;
  String query = '';
  bool archived = false, saving = false;
  late int mode = widget.focus == ProjectFocus.showcase
      ? 3
      : widget.initialTab == 1
          ? 1
          : widget.initialTab == 6
              ? 2
              : 0;

  static const _focusGuide = <ProjectFocus, (IconData, String, String)>{
    ProjectFocus.team: (
      Icons.groups_outlined,
      'الفرق',
      'أعضاء كل فريق يُدارون من بطاقة المشروع عبر زر «أعضاء الفريق»: إضافة عضو وتحديد دوره أو إزالته. الأسماء محلية على هذا الجهاز وليست عضويات أو صلاحيات خادمية.'
    ),
    ProjectFocus.submissions: (
      Icons.upload_file_outlined,
      'ملفات التسليم',
      'كل تسليم يُسجَّل من بطاقة المشروع عبر «نسخة تسليم» مع مرجع الملف أو الرابط ووصفه، وتُحفظ النسخ كلها ويمكن اختيار النسخة المعتمدة للمراجعة.'
    ),
    ProjectFocus.peerReview: (
      Icons.reviews_outlined,
      'مراجعة الأقران',
      'من بطاقة المشروع اختر «مراجعة زميل» لتقييم المشروع حسب معاييره، مع خيار المراجعة مجهولة الاسم. يظهر عدد المراجعات ومتوسطها على البطاقة.'
    ),
    ProjectFocus.supervisorReview: (
      Icons.grading_outlined,
      'تقييم المشرف',
      'حدد معايير التقييم وأوزانها من «المعايير»، ثم سجّل تقييم المشرف من «تسجيل المراجعة». الدرجة الموزونة تُحسب من المعايير، وهي تقييم محلي لا يغيّر درجات رسمية.'
    ),
  };
  int _counter = 0;
  String _id(String label) =>
      '${label}_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      final ps = widget.store.readRecords(ProjectTracker.projectsKey);
      final ts = widget.store.readRecords(ProjectTracker.tasksKey);
      final issues = ProjectTracker.validateAll(ps, ts);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      projects = ps;
      tasks = ts;
      projectsRaw = widget.store.read(ProjectTracker.projectsKey);
      tasksRaw = widget.store.read(ProjectTracker.tasksKey);
      if (selectedProject != null &&
          !projects.any((p) => p['id'] == selectedProject)) {
        selectedProject = null;
      }
      loadError = null;
    } catch (e) {
      loadError = 'فشل قراءة بيانات المشاريع؛ لم تُحذف: ${describeError(e)}';
    }
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> _save(List<Map<String, dynamic>> nextProjects,
      List<Map<String, dynamic>> nextTasks) async {
    if (saving || loadError != null) return false;
    final issues = ProjectTracker.validateAll(nextProjects, nextTasks);
    if (issues.isNotEmpty) {
      _toast(issues.first);
      return false;
    }
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({
        ProjectTracker.projectsKey: nextProjects,
        ProjectTracker.tasksKey: nextTasks,
      }, expectedRaw: {
        ProjectTracker.projectsKey: projectsRaw,
        ProjectTracker.tasksKey: tasksRaw
      });
      if (mounted) {
        setState(() {
          projects = nextProjects;
          tasks = nextTasks;
          projectsRaw = widget.store.read(ProjectTracker.projectsKey);
          tasksRaw = widget.store.read(ProjectTracker.tasksKey);
        });
      }
      return true;
    } catch (e) {
      _toast(
          'تغيرت البيانات أو فشل الحفظ. أعد تحميل الشاشة: ${describeError(e)}');
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<DateTime?> _pickDate(BuildContext ctx, DateTime? current) async {
    final date = await horizonShowDatePicker(
        context: ctx,
        initialDate: current?.toLocal() ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2100));
    if (date == null) return current;
    // End of chosen civil day in the device's current zone, stored UTC.
    return DateTime(date.year, date.month, date.day, 23, 59, 59).toUtc();
  }

  String _date(dynamic utc) {
    final date = DateTime.tryParse(utc?.toString() ?? '')?.toLocal();
    if (date == null) return 'دون موعد';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _editProject([Map<String, dynamic>? current]) async {
    if (saving || loadError != null) return;
    final title =
        TextEditingController(text: current?['title']?.toString() ?? '');
    final description =
        TextEditingController(text: current?['description']?.toString() ?? '');
    var priority = current?['priority']?.toString() ?? 'normal';
    DateTime? deadline =
        DateTime.tryParse(current?['dueUtc']?.toString() ?? '');
    String? validation;
    try {
      final result = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, description],
              child: StatefulBuilder(
                  builder: (ctx, refresh) => AlertDialog(
                        title: Text(current == null
                            ? 'مشروع تعليمي جديد'
                            : 'تحرير المشروع'),
                        content: SizedBox(
                            width: 600,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 200,
                                      decoration: const InputDecoration(
                                          labelText: 'اسم المشروع *')),
                                  TextField(
                                      controller: description,
                                      maxLines: 4,
                                      maxLength: 5000,
                                      decoration: const InputDecoration(
                                          labelText: 'الهدف ومخرجات المشروع')),
                                  AcademySelectField<String>(
                                      label: 'الأولوية',
                                      value: priority,
                                      icon: Icons.flag_outlined,
                                      options: ProjectTracker.priorities,
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => priority = v);
                                        }
                                      }),
                                  Row(children: [
                                    Expanded(
                                        child: Text(
                                            'الموعد النهائي: ${_date(deadline?.toIso8601String())}')),
                                    IconButton(
                                        tooltip: 'اختيار تاريخ',
                                        icon: const Icon(Icons.event),
                                        onPressed: () async {
                                          final d =
                                              await _pickDate(ctx, deadline);
                                          refresh(() => deadline = d);
                                        }),
                                    IconButton(
                                        tooltip: 'إزالة الموعد',
                                        icon: const Icon(Icons.close),
                                        onPressed: () =>
                                            refresh(() => deadline = null))
                                  ]),
                                  if (validation != null)
                                    Text(validation!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                try {
                                  final p = current == null
                                      ? ProjectTracker.createProject(
                                          id: _id('project'),
                                          title: title.text,
                                          description: description.text,
                                          priority: priority,
                                          deadline: deadline)
                                      : ProjectTracker.editProject(current,
                                          title: title.text,
                                          description: description.text,
                                          priority: priority,
                                          deadline: deadline);
                                  Navigator.pop(ctx, p);
                                } catch (e) {
                                  refresh(() => validation = describeError(e));
                                }
                              },
                              child: const Text('حفظ المشروع'))
                        ],
                      ))));
      if (result != null && mounted) {
        final next = [
          for (final p in projects)
            if (current == null || p['id'] != current['id']) p else result,
          if (current == null) result
        ];
        if (await _save(next, tasks) && mounted) {
          setState(() => selectedProject = result['id'] as String);
        }
      }
    } finally {
      title.dispose();
      description.dispose();
    }
  }

  Future<void> _editTask(Map<String, dynamic> project,
      [Map<String, dynamic>? current]) async {
    if (saving || loadError != null) return;
    final title =
        TextEditingController(text: current?['title']?.toString() ?? '');
    final description =
        TextEditingController(text: current?['description']?.toString() ?? '');
    final assignee =
        TextEditingController(text: current?['assignee']?.toString() ?? '');
    final evidence =
        TextEditingController(text: current?['evidence']?.toString() ?? '');
    var priority = current?['priority']?.toString() ?? 'normal';
    DateTime? deadline =
        DateTime.tryParse(current?['dueUtc']?.toString() ?? '');
    final dependencies = <String>{
      ...((current?['dependsOn'] as List?)?.cast<String>() ?? <String>[])
    };
    String? validation;
    final possible = tasks
        .where(
            (t) => t['projectId'] == project['id'] && t['id'] != current?['id'])
        .toList();
    try {
      final result = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, description, assignee, evidence],
              child: StatefulBuilder(
                  builder: (ctx, refresh) => AlertDialog(
                        title: Text(current == null
                            ? 'مهمة جديدة — ${project['title']}'
                            : 'تحرير مهمة'),
                        content: SizedBox(
                            width: 650,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 200,
                                      decoration: const InputDecoration(
                                          labelText: 'المهمة *')),
                                  TextField(
                                      controller: description,
                                      maxLines: 3,
                                      maxLength: 5000,
                                      decoration: const InputDecoration(
                                          labelText: 'الخطوات ومعيار الإنجاز')),
                                  TextField(
                                      controller: assignee,
                                      maxLength: 120,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'اسم المسؤول (وسم محلي، لا صلاحية حساب)')),
                                  TextField(
                                      controller: evidence,
                                      maxLines: 2,
                                      maxLength: 3000,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'مخرجات أو دليل التسليم النصي')),
                                  AcademySelectField<String>(
                                      label: 'أولوية المهمة',
                                      value: priority,
                                      icon: Icons.flag_outlined,
                                      options: ProjectTracker.priorities,
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => priority = v);
                                        }
                                      }),
                                  Row(children: [
                                    Expanded(
                                        child: Text(
                                            'الموعد النهائي: ${_date(deadline?.toIso8601String())}')),
                                    IconButton(
                                        tooltip: 'اختيار تاريخ',
                                        icon: const Icon(Icons.event),
                                        onPressed: () async {
                                          final d =
                                              await _pickDate(ctx, deadline);
                                          refresh(() => deadline = d);
                                        }),
                                    IconButton(
                                        tooltip: 'إزالة الموعد',
                                        icon: const Icon(Icons.close),
                                        onPressed: () =>
                                            refresh(() => deadline = null))
                                  ]),
                                  if (possible.isNotEmpty) ...[
                                    const Text(
                                        'لا يمكن إنجاز المهمة قبل إنجاز الاعتماديات المحددة:'),
                                    Wrap(spacing: 6, children: [
                                      for (final t in possible)
                                        FilterChip(
                                            label: Text(t['title'].toString()),
                                            selected:
                                                dependencies.contains(t['id']),
                                            onSelected: (v) => refresh(() {
                                                  if (v) {
                                                    dependencies
                                                        .add(t['id'] as String);
                                                  } else {
                                                    dependencies
                                                        .remove(t['id']);
                                                  }
                                                }))
                                    ]),
                                  ],
                                  if (validation != null)
                                    Text(validation!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                try {
                                  final item = current == null
                                      ? ProjectTracker.createTask(
                                          id: _id('task'),
                                          projectId: project['id'] as String,
                                          title: title.text,
                                          description: description.text,
                                          assignee: assignee.text,
                                          evidence: evidence.text,
                                          dependsOn: dependencies.toList(),
                                          priority: priority,
                                          deadline: deadline)
                                      : ProjectTracker.editTask(current,
                                          title: title.text,
                                          description: description.text,
                                          assignee: assignee.text,
                                          evidence: evidence.text,
                                          dependsOn: dependencies.toList(),
                                          priority: priority,
                                          deadline: deadline);
                                  final next = [
                                    for (final t in tasks)
                                      if (current == null ||
                                          t['id'] != current['id'])
                                        t
                                      else
                                        item,
                                    if (current == null) item
                                  ];
                                  final issues = ProjectTracker.validateAll(
                                      projects, next);
                                  if (issues.isNotEmpty) {
                                    throw FormatException(issues.first);
                                  }
                                  Navigator.pop(ctx, item);
                                } catch (e) {
                                  refresh(() => validation = describeError(e));
                                }
                              },
                              child: const Text('حفظ المهمة'))
                        ],
                      ))));
      if (result != null && mounted) {
        final next = [
          for (final t in tasks)
            if (current == null || t['id'] != current['id']) t else result,
          if (current == null) result
        ];
        await _save(projects, next);
      }
    } finally {
      title.dispose();
      description.dispose();
      assignee.dispose();
      evidence.dispose();
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> task, String status) async {
    try {
      final changed = ProjectTracker.changeTaskStatus(task, status, tasks);
      final updated = [
        for (final t in tasks)
          if (t['id'] == task['id']) changed else t
      ];
      await _save(projects, updated);
    } catch (e) {
      _toast(describeError(e));
    }
  }

  Future<void> _projectStatus(
      Map<String, dynamic> project, String status) async {
    try {
      final changed = ProjectTracker.setProjectStatus(project, status, tasks);
      await _save([
        for (final p in projects)
          if (p['id'] == project['id']) changed else p
      ], tasks);
    } catch (e) {
      _toast(describeError(e));
    }
  }

  Future<void> _exportCalendar() async {
    try {
      final items = ProjectSchedule.items(projects, tasks,
          now: DateTime.now(),
          horizon: 365,
          limit: ProjectSchedule.exportLimit);
      final ics = ProjectSchedule.toIcs(items, now: DateTime.now());
      await FilePicker.platform.saveFile(
          fileName: 'smart_horizons_projects.ics',
          type: FileType.custom,
          allowedExtensions: ['ics'],
          bytes: Uint8List.fromList(utf8.encode(ics)));
      _toast('صُدِّرت ${items.length} موعداً');
    } catch (e) {
      _toast('تعذّر التصدير: ${describeError(e)}');
    }
  }

  Future<void> _scheduleReminders() async {
    try {
      final now = DateTime.now();
      final items = ProjectSchedule.items(projects, tasks, now: now);
      await LocalReminders.instance
          .syncProjectReminders(ProjectSchedule.reminders(items, now: now));
      _toast('جُدولت تذكيرات المواعيد');
    } catch (e) {
      _toast(describeError(e));
    }
  }

  Widget _upcomingPanel() {
    final items =
        ProjectSchedule.items(projects, tasks, now: DateTime.now(), limit: 6);
    if (items.isEmpty) return const SizedBox.shrink();
    String when(int d) => d < 0
        ? 'متأخر ${-d} يوم'
        : d == 0
            ? 'اليوم'
            : 'بعد $d يوم';
    return HorizonPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('المواعيد القادمة',
          style: TextStyle(fontWeight: FontWeight.bold)),
      for (final it in items)
        Text('${it['title']} · ${when(it['days'] as int)}'),
      if (LocalReminders.instance.supported)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
                onPressed: saving ? null : _scheduleReminders,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('جدولة تذكيرات الهاتف'))),
    ]));
  }

  /// Readable message for a refused action; domain errors carry Arabic text.
  String _message(Object e) => e is StateError
      ? e.message.toString()
      : e is FormatException
          ? e.message
          : '$e';

  Future<void> _replaceProject(
          Map<String, dynamic> p, Map<String, dynamic> changed) =>
      _save([
        for (final row in projects)
          if (row['id'] == p['id']) changed else row
      ], tasks);

  Future<void> _workflowMove(Map<String, dynamic> p, String to) async {
    try {
      await _replaceProject(
          p, ProjectWorkflow.changeWorkflow(p, to, tasks: tasks));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _addSubmission(Map<String, dynamic> p) async {
    final ref = TextEditingController();
    final note = TextEditingController();
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [ref, note],
            child: AlertDialog(
                title: const Text('نسخة تسليم جديدة'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: ref,
                      maxLength: ProjectWorkflow.maxRef,
                      decoration: const InputDecoration(
                          labelText: 'مرجع الملف أو الرابط')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: note,
                      maxLines: 2,
                      decoration:
                          const InputDecoration(labelText: 'ملاحظة (اختياري)')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ النسخة')),
                ])));
    final reference = ref.text;
    final memo = note.text;
    ref.dispose();
    note.dispose();
    if (ok != true) return;
    try {
      await _replaceProject(p,
          ProjectWorkflow.addSubmission(p, reference: reference, note: memo));
    } catch (e) {
      _toast(_message(e));
    }
  }

  /// One criterion per line: معرّف | الاسم | الوزن
  List<Map<String, dynamic>> _parseCriteria(String text) {
    final rows = <Map<String, dynamic>>[];
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      rows.add({
        'id': parts.first.trim(),
        'name': parts.length > 1 ? parts[1].trim() : '',
        'weight': parts.length > 2 ? int.tryParse(parts[2].trim()) : null,
      });
    }
    return rows;
  }

  Future<void> _editCriteria(Map<String, dynamic> p) async {
    final text = TextEditingController(
        text: [
      for (final c in ProjectWorkflow.criteriaOf(p))
        '${c['id']} | ${c['name']} | ${c['weight']}',
    ].join('\n'));
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [text],
            child: AlertDialog(
                title: const Text('معايير التقييم'),
                content: SizedBox(
                    width: 480,
                    child: TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: text,
                        maxLines: 6,
                        decoration: const InputDecoration(
                            labelText:
                                'معرّف | الاسم | الوزن، في كل سطر (المجموع 100)'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ المعايير')),
                ])));
    final source = text.text;
    text.dispose();
    if (ok != true) return;
    try {
      await _replaceProject(
          p, ProjectWorkflow.setCriteria(p, _parseCriteria(source)));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _reviewDialog(Map<String, dynamic> p) async {
    final criteria = ProjectWorkflow.criteriaOf(p);
    if (criteria.isEmpty) {
      _toast('حدد معايير التقييم قبل المراجعة');
      return;
    }
    final reviewer = TextEditingController();
    final comment = TextEditingController();
    final scoreCtl = {
      for (final c in criteria) c['id'].toString(): TextEditingController()
    };
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [reviewer, comment],
            child: AlertDialog(
                title: const Text('تسجيل مراجعة المشرف'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: reviewer,
                      decoration:
                          const InputDecoration(labelText: 'معرّف المشرف')),
                  for (final c in criteria)
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: scoreCtl[c['id']],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText:
                                '${c['name']} (الوزن ${c['weight']}%) من 0 إلى 100')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: comment,
                      maxLines: 3,
                      decoration:
                          const InputDecoration(labelText: 'تعليق المشرف')),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ المراجعة')),
                ])));
    final reviewerId = reviewer.text;
    final memo = comment.text;
    final scores = <String, int>{};
    for (final e in scoreCtl.entries) {
      final v = int.tryParse(e.value.text.trim());
      if (v != null) scores[e.key] = v;
    }
    reviewer.dispose();
    comment.dispose();
    for (final c in scoreCtl.values) {
      c.dispose();
    }
    if (ok != true) return;
    try {
      await _replaceProject(
          p,
          ProjectWorkflow.review(p,
              reviewerId: reviewerId, scores: scores, comment: memo));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _addMember(Map<String, dynamic> p) async {
    final id = TextEditingController();
    final name = TextEditingController();
    var role = 'member';
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [id, name],
            child: StatefulBuilder(
                builder: (ctx, setD) => AlertDialog(
                        title: const Text('إضافة عضو للفريق'),
                        content:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: id,
                              decoration: const InputDecoration(
                                  labelText: 'معرّف العضو')),
                          TextField(
                              controller: name,
                              maxLength: 80,
                              decoration:
                                  const InputDecoration(labelText: 'الاسم')),
                          AcademySelectField<String>(
                              label: 'دور العضو',
                              icon: Icons.admin_panel_settings_outlined,
                              value: role,
                              options: const {
                                'member': 'عضو',
                                'owner': 'مالك المشروع'
                              },
                              onChanged: (v) =>
                                  setD(() => role = v ?? 'member')),
                        ]),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('إضافة')),
                        ]))));
    final memberId = id.text;
    final memberName = name.text;
    id.dispose();
    name.dispose();
    if (ok != true) return;
    try {
      await _replaceProject(
          p,
          ProjectWorkflow.addMember(p,
              id: memberId, name: memberName, role: role));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _addMilestone(Map<String, dynamic> p) async {
    final id = TextEditingController();
    final title = TextEditingController();
    final due = TextEditingController();
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [id, title, due],
            child: AlertDialog(
                title: const Text('مرحلة جديدة'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: id,
                      decoration:
                          const InputDecoration(labelText: 'معرّف المرحلة')),
                  TextField(
                      controller: title,
                      maxLength: 120,
                      decoration: const InputDecoration(labelText: 'العنوان')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: due,
                      decoration: const InputDecoration(
                          labelText: 'الموعد YYYY-MM-DD')),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إضافة')),
                ])));
    final mid = id.text, mtitle = title.text, mdue = due.text;
    id.dispose();
    title.dispose();
    due.dispose();
    if (ok != true) return;
    try {
      await _replaceProject(p,
          ProjectWorkflow.addMilestone(p, id: mid, title: mtitle, due: mdue));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _peerReviewDialog(Map<String, dynamic> p) async {
    final criteria = ProjectWorkflow.criteriaOf(p);
    if (criteria.isEmpty) {
      _toast('لا توجد معايير للتقييم');
      return;
    }
    final reviewer = TextEditingController();
    final scoreCtl = {
      for (final c in criteria) c['id'].toString(): TextEditingController()
    };
    var anonymous = true;
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [reviewer],
            child: StatefulBuilder(
                builder: (ctx, setD) => AlertDialog(
                        title: const Text('مراجعة زميل'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: reviewer,
                                  decoration: const InputDecoration(
                                      labelText: 'معرّفك كمراجع')),
                              for (final c in criteria)
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: scoreCtl[c['id']],
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                        labelText:
                                            '${c['name']} (الوزن ${c['weight']}%) من 0 إلى 100')),
                              SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('مراجعة مجهولة الاسم'),
                                  value: anonymous,
                                  onChanged: (v) => setD(() => anonymous = v)),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ')),
                        ]))));
    final reviewerId = reviewer.text;
    final scores = <String, int>{};
    for (final e in scoreCtl.entries) {
      final v = int.tryParse(e.value.text.trim());
      if (v != null) scores[e.key] = v;
    }
    reviewer.dispose();
    for (final c in scoreCtl.values) {
      c.dispose();
    }
    if (ok != true) return;
    try {
      await _replaceProject(
          p,
          ProjectWorkflow.addPeerReview(p,
              reviewerId: reviewerId, scores: scores, anonymous: anonymous));
    } catch (e) {
      _toast(_message(e));
    }
  }

  Future<void> _showcaseAction(Map<String, dynamic> p, String action) async {
    try {
      final Map<String, dynamic> changed = action == 'consent'
          ? ProjectWorkflow.setShowcaseConsent(p,
              consent: p['showcaseConsent'] != true)
          : ProjectWorkflow.publishShowcase(p, publish: p['showcase'] != true);
      await _replaceProject(p, changed);
    } catch (e) {
      _toast(_message(e));
    }
  }

  Widget _teamRow(Map<String, dynamic> p) {
    final members = [
      for (final m in (p['members'] as List? ?? const [])) m as Map
    ];
    final milestones = [
      for (final m in (p['milestones'] as List? ?? const [])) m as Map
    ];
    final done = milestones.where((m) => m['done'] == true).length;
    final peers = ProjectWorkflow.peerSummary(p);
    final state = ProjectWorkflow.stateOf(p);
    return Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Chip(
              avatar: const Icon(Icons.group_outlined, size: 16),
              label: Text('الفريق ${members.length}')),
          PopupMenuButton<String>(
              constraints: const BoxConstraints(
                  minWidth: 210, maxWidth: 350, maxHeight: 430),
              position: PopupMenuPosition.under,
              tooltip: 'أعضاء الفريق',
              onSelected: saving
                  ? null
                  : (v) async {
                      if (v == '__add') {
                        await _addMember(p);
                        return;
                      }
                      try {
                        await _replaceProject(
                            p, ProjectWorkflow.removeMember(p, v));
                      } catch (e) {
                        _toast(_message(e));
                      }
                    },
              itemBuilder: (_) => [
                    AcademyPremiumMenu.action<String>(
                        '__add', 'إضافة عضو', Icons.person_add_alt_rounded),
                    for (final m in members)
                      if (m['role'] != 'owner')
                        AcademyPremiumMenu.action<String>(m['id'].toString(),
                            'إزالة ${m['name']}', Icons.person_remove_outlined),
                  ],
              icon: const Icon(Icons.person_add_alt_outlined)),
          Chip(
              avatar: const Icon(Icons.flag_outlined, size: 16),
              label: Text('المراحل $done/${milestones.length}')),
          PopupMenuButton<String>(
              constraints: const BoxConstraints(
                  minWidth: 210, maxWidth: 350, maxHeight: 430),
              position: PopupMenuPosition.under,
              tooltip: 'المراحل',
              onSelected: saving
                  ? null
                  : (v) async {
                      if (v == '__add') {
                        await _addMilestone(p);
                        return;
                      }
                      try {
                        await _replaceProject(
                            p, ProjectWorkflow.completeMilestone(p, v));
                      } catch (e) {
                        _toast(_message(e));
                      }
                    },
              itemBuilder: (_) => [
                    AcademyPremiumMenu.action<String>(
                        '__add', 'إضافة مرحلة', Icons.add_task_rounded),
                    for (final m in milestones)
                      if (m['done'] != true)
                        AcademyPremiumMenu.action<String>(m['id'].toString(),
                            'إنجاز ${m['title']}', Icons.task_alt_rounded),
                  ],
              icon: const Icon(Icons.flag_circle_outlined)),
          if (state == 'submitted')
            TextButton(
                onPressed: saving ? null : () => _peerReviewDialog(p),
                child: Text('مراجعة زميل (${peers.count})')),
          if (peers.average != null)
            Chip(label: Text('متوسط الأقران ${peers.average}')),
          if (state == 'completed')
            PopupMenuButton<String>(
                constraints: const BoxConstraints(
                    minWidth: 210, maxWidth: 350, maxHeight: 430),
                position: PopupMenuPosition.under,
                tooltip: 'معرض المشاريع',
                onSelected: saving ? null : (v) => _showcaseAction(p, v),
                itemBuilder: (_) => [
                      AcademyPremiumMenu.action<String>(
                          'consent',
                          p['showcaseConsent'] == true
                              ? 'سحب موافقة العرض'
                              : 'الموافقة على العرض',
                          Icons.verified_user_outlined),
                      if (p['showcaseConsent'] == true)
                        AcademyPremiumMenu.action<String>(
                            'publish',
                            p['showcase'] == true
                                ? 'إخفاء من المعرض'
                                : 'نشر في المعرض',
                            Icons.publish_outlined),
                    ],
                icon: const Icon(Icons.collections_outlined)),
        ]);
  }

  Widget _workflowRow(Map<String, dynamic> p) {
    final state = ProjectWorkflow.stateOf(p);
    final next = [
      for (final to in ProjectWorkflow.transitions[state] ?? const <String>{})
        if (to != 'reviewed' && to != 'completed' && to != 'returned') to
    ];
    final decision = state == 'reviewed'
        ? const ['completed', 'returned']
        : const <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
                avatar: const Icon(Icons.timeline, size: 16),
                label: Text(
                    'سير العمل: ${ProjectWorkflow.labels[state] ?? state}')),
            if (next.isNotEmpty)
              PopupMenuButton<String>(
                  constraints: const BoxConstraints(
                      minWidth: 210, maxWidth: 350, maxHeight: 430),
                  position: PopupMenuPosition.under,
                  tooltip: 'الانتقال التالي',
                  onSelected: saving ? null : (v) => _workflowMove(p, v),
                  itemBuilder: (_) => [
                        for (final to in next)
                          AcademyPremiumMenu.action<String>(
                              to,
                              ProjectWorkflow.labels[to]!,
                              Icons.arrow_circle_left_outlined)
                      ],
                  icon: const Icon(Icons.keyboard_double_arrow_left)),
            if (state == 'in_progress' || state == 'returned')
              TextButton(
                  onPressed: saving ? null : () => _addSubmission(p),
                  child: const Text('نسخة تسليم')),
            if (state == 'idea' ||
                state == 'planning' ||
                state == 'in_progress' ||
                state == 'returned')
              TextButton(
                  onPressed: saving ? null : () => _editCriteria(p),
                  child: const Text('المعايير')),
            if (state == 'submitted')
              TextButton(
                  onPressed: saving ? null : () => _reviewDialog(p),
                  child: const Text('تسجيل المراجعة')),
            if (decision.isNotEmpty)
              PopupMenuButton<String>(
                  constraints: const BoxConstraints(
                      minWidth: 210, maxWidth: 350, maxHeight: 430),
                  position: PopupMenuPosition.under,
                  tooltip: 'قرار المشرف',
                  onSelected: saving ? null : (v) => _workflowMove(p, v),
                  itemBuilder: (_) => [
                        for (final to in decision)
                          AcademyPremiumMenu.action<String>(
                              to,
                              ProjectWorkflow.labels[to]!,
                              Icons.arrow_circle_left_outlined)
                      ],
                  icon: const Icon(Icons.gavel_outlined)),
          ]),
      _teamRow(p),
    ]);
  }

  Widget _projectCard(Map<String, dynamic> p) {
    final s = ProjectTracker.summary(p, tasks);
    final theme = Theme.of(context);
    final active = selectedProject == p['id'];
    return HorizonPanel(
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: AcademyDesignMetrics.scaled(context, 20),
            side: BorderSide(
                color: active
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant)),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HorizonListRow(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                      child: Icon(p['status'] == 'completed'
                          ? Icons.verified_outlined
                          : Icons.rocket_launch_outlined)),
                  title: Text(p['title'].toString(),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      '${ProjectTracker.statuses[p['status']]} · ${_date(p['dueUtc'])}\n${p['description']}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis),
                  onTap: () => setState(() {
                        selectedProject = p['id'] as String;
                        mode = 1;
                      })),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: (s['percent'] ?? 0) / 100, minHeight: 7),
              const SizedBox(height: 7),
              HorizonFlow(spacing: 6, runSpacing: 5, children: [
                HorizonInfoChip(
                    label: Text('المهام ${s['done']}/${s['total']}')),
                HorizonInfoChip(label: Text('التأخير ${s['overdue']}')),
                HorizonInfoChip(label: Text('المعطلة ${s['blocked']}')),
              ]),
              _workflowRow(p),
              Wrap(spacing: 4, children: [
                OutlinedButton.icon(
                    onPressed: () => setState(() {
                          selectedProject = p['id'] as String;
                          mode = 1;
                        }),
                    icon: const Icon(Icons.view_kanban_outlined),
                    label: const Text('لوحة المهام')),
                IconButton(
                    tooltip: 'تحرير المشروع',
                    onPressed: saving ? null : () => _editProject(p),
                    icon: const Icon(Icons.edit_outlined)),
                PopupMenuButton<String>(
                    constraints: const BoxConstraints(
                        minWidth: 210, maxWidth: 350, maxHeight: 430),
                    position: PopupMenuPosition.under,
                    tooltip: 'حالة المشروع',
                    onSelected: (v) => _projectStatus(p, v),
                    itemBuilder: (_) => [
                          for (final e in ProjectTracker.statuses.entries)
                            AcademyPremiumMenu.action<String>(
                                e.key, e.value, Icons.tune_rounded)
                        ],
                    icon: const Icon(Icons.autorenew_outlined)),
                IconButton(
                    tooltip: p['archived'] == true
                        ? 'استعادة المشروع'
                        : 'أرشفة المشروع',
                    onPressed: saving
                        ? null
                        : () async {
                            final next = [
                              for (final row in projects)
                                if (row['id'] == p['id'])
                                  ProjectTracker.archiveProject(row)
                                else
                                  row
                            ];
                            await _save(next, tasks);
                          },
                    icon: Icon(p['archived'] == true
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined)),
              ]),
            ])));
  }

  Widget _taskList(Map<String, dynamic> p, String status,
      List<Map<String, dynamic>> related) {
    final theme = Theme.of(context);
    final filtered = related.where((t) => t['status'] == status).toList();
    return HorizonPanel(
        padding: EdgeInsets.zero,
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      '${ProjectTracker.taskStatuses[status]} (${filtered.length})',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (filtered.isEmpty)
                    const HorizonInlineEmpty('لا توجد مهام في هذه الحالة'),
                  if (filtered.length > 100)
                    const Text('تُعرض أول 100 مهمة لتقليل ازدحام الشاشة.'),
                  for (final t in filtered.take(100))
                    HorizonPanel(
                        padding: EdgeInsets.zero,
                        child: Padding(
                            padding: const EdgeInsets.all(9),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t['title'].toString(),
                                      style: theme.textTheme.titleMedium),
                                  Text(t['description'].toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall),
                                  Text(
                                      'المسؤول: ${t['assignee'].toString().isEmpty ? 'غير محدد' : t['assignee']} '
                                      '· الموعد: ${_date(t['dueUtc'])}'),
                                  if ((t['evidence'] as String).isNotEmpty)
                                    Text('دليل التسليم: ${t['evidence']}',
                                        maxLines: 2),
                                  if ((t['dependsOn'] as List).isNotEmpty)
                                    Text(
                                        'المتطلبات السابقة غير المكتملة: ${ProjectTracker.unmetDependencies(t, tasks).length}',
                                        style: theme.textTheme.bodySmall),
                                  Wrap(spacing: 3, children: [
                                    IconButton(
                                        tooltip: 'تحرير المهمة',
                                        onPressed: saving
                                            ? null
                                            : () => _editTask(p, t),
                                        icon: const Icon(Icons.edit_outlined)),
                                    PopupMenuButton<String>(
                                        constraints: const BoxConstraints(
                                            minWidth: 210,
                                            maxWidth: 350,
                                            maxHeight: 430),
                                        position: PopupMenuPosition.under,
                                        tooltip: 'تغيير حالة المهمة',
                                        icon: const Icon(Icons.pending_actions),
                                        onSelected: (v) => _changeStatus(t, v),
                                        itemBuilder: (_) => [
                                              for (final e in ProjectTracker
                                                  .taskStatuses.entries)
                                                AcademyPremiumMenu.action<
                                                        String>(e.key, e.value,
                                                    Icons.tune_rounded)
                                            ]),
                                  ]),
                                ]))),
                ])));
  }

  /// Completed projects published to the showcase.
  static List<Map<String, dynamic>> _showcased(
          List<Map<String, dynamic>> list) =>
      [
        for (final p in list)
          if (p['showcase'] == true &&
              ProjectWorkflow.stateOf(p) == 'completed')
            p
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = ProjectTracker.searchProjects(projects,
        query: query, archived: archived);
    final selected = list.where((e) => e['id'] == selectedProject).firstOrNull;
    final usable = selected ?? (list.isEmpty ? null : list.first);
    final related = usable == null
        ? <Map<String, dynamic>>[]
        : tasks.where((t) => t['projectId'] == usable['id']).toList();
    if (mode == 2) {
      related.sort((a, b) => (a['dueUtc']?.toString() ?? '9999')
          .compareTo(b['dueUtc']?.toString() ?? '9999'));
    }
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('إدارة المشاريع التعليمية'),
            bottom: const HorizonAppBarAccent(),
            actions: [
              IconButton(
                  tooltip: 'نسخ تقرير مشاريع CSV',
                  onPressed: loadError == null
                      ? () async {
                          await Clipboard.setData(ClipboardData(
                              text: ProjectTracker.toCsv(projects, tasks)));
                          _toast('نُسخ التقرير المحلي CSV');
                        }
                      : null,
                  icon: const Icon(Icons.analytics_outlined)),
              IconButton(
                  tooltip: 'تصدير المواعيد ICS',
                  onPressed: loadError == null ? _exportCalendar : null,
                  icon: const Icon(Icons.event_outlined)),
              IconButton(
                  tooltip: 'إعادة التحميل',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(_load)),
            ]),
        floatingActionButton: autoHideFab(loadError != null || saving
            ? null
            : FloatingActionButton.extended(
                onPressed: usable != null && (mode == 1 || mode == 2)
                    ? () => _editTask(usable)
                    : () => _editProject(),
                icon: const Icon(Icons.add),
                label: Text(usable != null && (mode == 1 || mode == 2)
                    ? 'مهمة جديدة'
                    : 'مشروع جديد'))),
        body: loadError != null
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SelectableText(loadError!)))
            : HorizonListView.children(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 95),
                children: [
                    Container(
                        padding: const EdgeInsets.all(19),
                        decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              theme.colorScheme.primaryContainer,
                              theme.colorScheme.surfaceContainerHigh
                            ]),
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 22)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('من الفكرة إلى دليل الإنجاز',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                              const Text(
                                  'مشاريع ذات مهام واعتماديات ومواعيد ومؤشرات فعلية. المسؤولون أسماء محلية وليست عضويات أو صلاحيات خادمية.'),
                              const SizedBox(height: 8),
                              HorizonFlow(spacing: 7, children: [
                                HorizonInfoChip(
                                    label: Text(
                                        'المشاريع ${projects.where((p) => p['archived'] != true).length}')),
                                HorizonInfoChip(
                                    label: Text('المهام ${tasks.length}')),
                                HorizonInfoChip(
                                    label: Text(
                                        'المنجزة ${tasks.where((t) => t['status'] == 'done').length}'))
                              ]),
                              const SizedBox(height: 10),
                              Semantics(
                                  label:
                                      'المهام المنجزة ${tasks.where((t) => t['status'] == 'done').length} من ${tasks.length}',
                                  child: LinearProgressIndicator(
                                      value: tasks.isEmpty
                                          ? 0
                                          : tasks
                                                  .where((t) =>
                                                      t['status'] == 'done')
                                                  .length /
                                              tasks.length,
                                      minHeight: 9)),
                              const SizedBox(height: 6),
                              Text(
                                  'نسبة الإنجاز الفعلية: ${tasks.isEmpty ? 0 : (100 * tasks.where((t) => t['status'] == 'done').length / tasks.length).round()}%'),
                            ])),
                    const SizedBox(height: 12),
                    Wrap(spacing: 7, children: [
                      ChoiceChip(
                          label: const Text('المشاريع'),
                          selected: mode == 0,
                          onSelected: (_) => setState(() => mode = 0)),
                      ChoiceChip(
                          label: const Text('لوحة المهام'),
                          selected: mode == 1,
                          onSelected: (_) => setState(() => mode = 1)),
                      ChoiceChip(
                          label: const Text('المواعيد'),
                          selected: mode == 2,
                          onSelected: (_) => setState(() => mode = 2)),
                      ChoiceChip(
                          label: const Text('معرض الأعمال'),
                          selected: mode == 3,
                          onSelected: (_) => setState(() => mode = 3)),
                    ]),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            labelText: 'ابحث عن مشروع'),
                        onChanged: (v) => setState(() => query = v)),
                    SwitchListTile(
                        title: const Text('عرض المشاريع المؤرشفة'),
                        value: archived,
                        onChanged: (v) => setState(() => archived = v)),
                    if (_focusGuide[widget.focus] case final guide?)
                      HorizonPanel(
                          variant: HorizonPanelVariant.outlined,
                          child: HorizonListRow(
                              leading: Icon(guide.$1),
                              title: Text(guide.$2),
                              subtitle: Text(guide.$3))),
                    _upcomingPanel(),
                    if (mode == 3) ...[
                      Text('معرض الأعمال', style: theme.textTheme.titleMedium),
                      const Text(
                          'المشاريع المكتملة التي وافق أصحابها على عرضها ونُشرت في المعرض. النشر والإخفاء من قائمة «معرض المشاريع» في بطاقة المشروع المكتمل.'),
                      if (_showcased(list).isEmpty)
                        HorizonEmptyState(
                            icon: Icons.collections_bookmark_outlined,
                            title: 'لا توجد أعمال منشورة في المعرض بعد',
                            body:
                                'أكمل مشروعًا، ثم سجّل موافقة العرض وانشره من بطاقته.'),
                      for (final p in _showcased(list).take(80))
                        _projectCard(p),
                    ] else if (mode == 0) ...[
                      if (list.isEmpty)
                        HorizonEmptyState(
                            icon: Icons.folder_open_outlined,
                            title: 'لا توجد مشاريع بعد',
                            body:
                                'أنشئ مشروعاً وحدد مهامه وأولوياته ومخرجاته.'),
                      if (list.length > 80)
                        HorizonPanel(
                            child: Text(
                                'تُعرض أول 80 مشروعاً حفاظاً على سرعة العرض. استخدم البحث لتحديد المشروع المطلوب.')),
                      for (final p in list.take(80)) _projectCard(p),
                    ] else ...[
                      if (usable == null)
                        HorizonEmptyState(
                            icon: Icons.info_outline,
                            title: 'أنشئ مشروعاً أولاً',
                            body: 'تحتاج المهام والمواعيد إلى مشروع مرتبط.'),
                      if (usable != null) ...[
                        AcademySelectField<String>(
                            key: ValueKey(usable['id']),
                            label: 'المشروع النشط',
                            value: usable['id'] as String,
                            icon: Icons.folder_open_outlined,
                            options: {
                              for (final p in list)
                                p['id'] as String: p['title'].toString()
                            },
                            onChanged: (value) =>
                                setState(() => selectedProject = value)),
                        const SizedBox(height: 12),
                        if (mode == 1) ...[
                          for (final status in ProjectTracker.taskStatuses.keys)
                            _taskList(usable, status, related),
                        ] else ...[
                          Text(
                              'المواعيد حسب تاريخ التسليم · ${related.length} مهمة',
                              style: theme.textTheme.titleMedium),
                          for (final t in related.take(150))
                            HorizonListRow(
                                leading: const Icon(Icons.event_note_outlined),
                                title: Text(t['title'].toString()),
                                subtitle: Text(
                                    '${_date(t['dueUtc'])} · ${ProjectTracker.taskStatuses[t['status']]}'),
                                onTap: () => _editTask(usable, t)),
                          if (related.isEmpty)
                            HorizonEmptyState(
                                icon: Icons.inbox_outlined,
                                title: 'لا توجد مهام مؤرخة بعد'),
                        ],
                      ],
                    ],
                  ]));
  }
}
