import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/projects/project_tracker.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final now = DateTime.utc(2026, 11, 14, 9);
  Map<String, dynamic> project() => ProjectTracker.createProject(
      id: 'p1',
      title: 'مشروع مختبر الاتصالات',
      priority: 'high',
      deadline: now.add(const Duration(days: 5)),
      now: now);
  Map<String, dynamic> first() => ProjectTracker.createTask(
      id: 't1', projectId: 'p1', title: 'تصميم التجربة', now: now);
  Map<String, dynamic> second() => ProjectTracker.createTask(
      id: 't2',
      projectId: 'p1',
      title: 'تحليل النتائج',
      dependsOn: ['t1'],
      now: now);

  test('إنشاء مشروع ومهام مترابطة قابلة للحفظ', () {
    expect(
        ProjectTracker.validateAll([project()], [first(), second()]), isEmpty);
    expect(ProjectTracker.summary(project(), [first(), second()])['total'], 2);
    expect(
        ProjectTracker.searchProjects([project()], query: 'مشروع مختبر').length,
        1);
  });

  test('تمنع حالة الإنجاز إنجاز مهمة قبل متطلباتها', () {
    expect(
        () => ProjectTracker.changeTaskStatus(
            second(), 'done', [first(), second()]),
        throwsStateError);
    final doneFirst = ProjectTracker.changeTaskStatus(
        first(), 'done', [first(), second()],
        now: now);
    final doneSecond = ProjectTracker.changeTaskStatus(
        second(), 'done', [doneFirst, second()],
        now: now);
    expect(ProjectTracker.validateAll([project()], [doneFirst, doneSecond]),
        isEmpty);
    expect(
        ProjectTracker.summary(project(), [doneFirst, doneSecond])['percent'],
        100);
    expect(
        () => ProjectTracker.changeTaskStatus(
            doneFirst, 'todo', [doneFirst, doneSecond]),
        throwsStateError);
  });

  test('إكمال المشروع يتطلب مهاماً منجزة، والأرشفة لا تحذف المهام', () {
    expect(
        () => ProjectTracker.setProjectStatus(
            project(), 'completed', [first(), second()]),
        throwsStateError);
    final d1 = ProjectTracker.changeTaskStatus(
        first(), 'done', [first(), second()],
        now: now);
    final d2 = ProjectTracker.changeTaskStatus(second(), 'done', [d1, second()],
        now: now);
    final completed = ProjectTracker.setProjectStatus(
        project(), 'completed', [d1, d2],
        now: now);
    expect(ProjectTracker.validateAll([completed], [d1, d2]), isEmpty);
    final archived = ProjectTracker.archiveProject(completed, now: now);
    expect(archived['archived'], isTrue);
    expect(ProjectTracker.searchProjects([archived]), isEmpty);
    expect(ProjectTracker.searchProjects([archived], archived: true).length, 1);
  });

  test('يكشف الاعتماديات الدائرية والمفقودة والعابرة للمشروع', () {
    final a = {
      ...first(),
      'dependsOn': ['t2']
    };
    expect(ProjectTracker.validateAll([project()], [a, second()]), isNotEmpty);
    expect(
        ProjectTracker.validateAll([
          project()
        ], [
          first(),
          {
            ...second(),
            'dependsOn': ['missing']
          },
        ]),
        isNotEmpty);
    expect(
        ProjectTracker.validateAll([
          project(),
          ProjectTracker.createProject(id: 'p2', title: 'ثان', now: now)
        ], [
          first(),
          {...second(), 'projectId': 'p2'},
        ]),
        isNotEmpty);
  });

  test('يرفض بيانات مكررة وخاطئة ولا يسمح بوهم الصلاحيات', () {
    expect(ProjectTracker.validateProjects([project(), project()]), isNotEmpty);
    expect(
        ProjectTracker.validateTasks([
          {...first(), 'priority': 'impossible'}
        ]),
        isNotEmpty);
    final update = ProjectTracker.editTask(first(),
        title: 'تحديث',
        description: 'شرح',
        priority: 'urgent',
        assignee: 'طالب 1',
        evidence: 'رابط ملف محلي',
        dependsOn: [],
        now: now);
    expect(update['assignee'], 'طالب 1');
    expect(update['id'], 't1');
    expect(ProjectTracker.validateAll([project()], [update]), isEmpty);
  });

  test('تقرير CSV يستخدم الأرقام الفعلية للمشاريع', () {
    final csv = ProjectTracker.toCsv([project()], [first(), second()]);
    expect(csv, contains('مشروع مختبر الاتصالات'));
    expect(csv, contains('"2","0","0"'));
  });

  test('تصدير CSV يمنع تنفيذ نص الخلايا على شكل صيغ', () {
    final unsafe = ProjectTracker.createProject(
        id: 'p-unsafe', title: '=HYPERLINK("https://bad.example")', now: now);
    final csv = ProjectTracker.toCsv([unsafe], []);
    expect(csv, contains("'=HYPERLINK"));
    expect(csv, contains('""https://bad.example""'));
  });

  test('النسخ الاحتياطي يرفض المشاريع أو المهام وحدها والعلاقات المكسورة', () {
    final payload = WorkspaceBackupCodec.encode({
      ProjectTracker.projectsKey: [project()],
      ProjectTracker.tasksKey: [first()],
    }, exportedAt: now);
    expect(
        WorkspaceBackupCodec.decode(
                payload, [ProjectTracker.projectsKey, ProjectTracker.tasksKey])
            .length,
        2);
    final partial = WorkspaceBackupCodec.encode({
      ProjectTracker.tasksKey: [first()]
    }, exportedAt: now);
    expect(
        () => WorkspaceBackupCodec.decode(
            partial, [ProjectTracker.projectsKey, ProjectTracker.tasksKey]),
        throwsFormatException);
    final orphan = WorkspaceBackupCodec.encode({
      ProjectTracker.projectsKey: [project()],
      ProjectTracker.tasksKey: [
        {...first(), 'projectId': 'missing'}
      ],
    }, exportedAt: now);
    expect(
        () => WorkspaceBackupCodec.decode(
            orphan, [ProjectTracker.projectsKey, ProjectTracker.tasksKey]),
        throwsFormatException);
  });
}
