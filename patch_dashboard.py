from pathlib import Path
p=Path('/mnt/data/sh_v399/lib/features/home/learner_dashboard_screen.dart')
s=p.read_text()
# Add new modular imports.
anchor="import 'widgets/learner_motivation_banner.dart';\n"
assert anchor in s
s=s.replace(anchor,"""import 'widgets/student_dashboard_premium.dart';
import 'widgets/student_journey_panel.dart';
import 'widgets/student_period_insights.dart';
import 'widgets/student_recent_activity.dart';
import 'widgets/student_examples_preview.dart';
import '../../core/home/student_visual_settings.dart';
import '../../core/home/learner_motivation.dart';
""",1)
# Remove unused imports only after removal.
s=s.replace("import 'dart:convert';\n",'',1)
s=s.replace("import 'package:file_picker/file_picker.dart';\n",'',1)
s=s.replace("import '../../core/home/dashboard_report.dart';\n",'',1)
# keep services Clipboard usage? query after.
s=s.replace('  int previousWeekTotal = 0;\n','')
s=s.replace('  int? _selectedWeekDay;\n','')
# Remove week day helpers
start=s.index('  List<Widget> _weekDayRows(int day) {')
end=s.index('  @override\n  void initState()',start)
s=s[:start]+'''  StudentVisualSettings visual = const StudentVisualSettings();
  bool _visualEditing = false;
  StudentVisualSettings? _visualSnapshot;
  List<Map<String,String>> allRecent = [];

  void _startVisualEditing() {
    setState(() { _visualSnapshot = visual; _visualEditing = true; });
  }

  Future<void> _saveVisualEditing() async {
    try {
      await widget.store.write(StudentVisualSettings.key,visual.encode());
      if(!mounted)return;
      setState(() { _visualEditing=false; _visualSnapshot=null; });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:Text('تم حفظ تخصيص لوحة الطالب')));
    } catch(error) {
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:Text('تعذر حفظ التخصيص: $error')));
    }
  }

  void _cancelVisualEditing() => setState(() {
    visual=_visualSnapshot??const StudentVisualSettings();
    _visualSnapshot=null;
    _visualEditing=false;
  });

  void _resetVisualPreview() => setState(() => visual=const StudentVisualSettings());

  Widget _personalizationControls() {
    final theme=Theme.of(context);
    return Card(child:Padding(padding:const EdgeInsets.all(10),
      child:Wrap(spacing:8,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,
        children:[
          if(!_visualEditing)
            FilledButton.tonalIcon(onPressed:_startVisualEditing,
              icon:const Icon(Icons.dashboard_customize_outlined),
              label:const Text('تخصيص اللوحة'))
          else ...[
            FilledButton.icon(onPressed:_saveVisualEditing,
              icon:const Icon(Icons.save_outlined),label:const Text('حفظ التخصيص')),
            OutlinedButton.icon(onPressed:_cancelVisualEditing,
              icon:const Icon(Icons.close_rounded),label:const Text('إلغاء التخصيص')),
            TextButton.icon(onPressed:_resetVisualPreview,
              icon:const Icon(Icons.restart_alt_rounded),label:const Text('استعادة الافتراضي')),
            DropdownButton<String>(value:visual.density,
              items:const [
                DropdownMenuItem(value:'comfortable',child:Text('عرض مريح')),
                DropdownMenuItem(value:'balanced',child:Text('عرض متوازن')),
                DropdownMenuItem(value:'compact',child:Text('عرض مكثف'))],
              onChanged:(v){if(v!=null)setState(()=>visual=visual.copyWith(density:v));}),
            DropdownButton<String>(value:visual.accent,
              items:const [
                DropdownMenuItem(value:'ocean',child:Text('أزرق سماوي')),
                DropdownMenuItem(value:'emerald',child:Text('زمردي')),
                DropdownMenuItem(value:'violet',child:Text('بنفسجي'))],
              onChanged:(v){if(v!=null)setState(()=>visual=visual.copyWith(accent:v));}),
            DropdownButton<int>(value:visual.activityLimit,
              items:const [3,5,10,20,30].map((n)=>DropdownMenuItem(
                value:n,child:Text('آخر $n أنشطة'))).toList(),
              onChanged:(v){if(v!=null)setState(()=>visual=visual.copyWith(activityLimit:v));}),
            FilterChip(label:const Text('اتجاهات التعلم'),
              selected:visual.showTrends,onSelected:(v)=>setState(() =>
                visual=visual.copyWith(showTrends:v))),
            FilterChip(label:const Text('وصول سريع'),
              selected:visual.showQuickAccess,onSelected:(v)=>setState(() =>
                visual=visual.copyWith(showQuickAccess:v))),
          ],
          OutlinedButton.icon(onPressed:_editLayout,
            icon:const Icon(Icons.grid_view_rounded),label:const Text('ترتيب الأقسام وإظهارها')),
          if(_visualEditing) Text('معاينة غير محفوظة',
            style:theme.textTheme.labelSmall?.copyWith(color:theme.colorScheme.error)),
        ])));
  }

'''+s[end:]
# refresh preferences only when not editing
anchor="      layout = DashboardLayout.decode(widget.store.read(DashboardLayout.key));\n"
assert anchor in s
s=s.replace(anchor,anchor+"      if (!_visualEditing) visual = StudentVisualSettings.decode(widget.store.read(StudentVisualSettings.key));\n",1)
s=s.replace('      previousWeekTotal = DashboardActivity.completionsInWeek(plan, weeksAgo: 1);\n','')
s=s.replace('      recent = RecentActivity.build(plan: plan, progress: progress, nodes: nodes, assessments: assessments);',
"      allRecent = RecentActivity.build(plan: plan, progress: progress, nodes: nodes, assessments: assessments, limit: 100000);\n      recent = allRecent.take(15).toList();")
s=s.replace('      previousWeekTotal = 0;\n','')
s=s.replace('      recent = [];\n','      recent = [];\n      allRecent = [];\n',1)
# drop old export helper block
start=s.index('  String _reportText() {')
end=s.index('  Future<void> _editSettings() async {',start)
s=s[:start]+'''  Future<void> _openFullActivity() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
      StudentActivityLogScreen(events:allRecent)));
  }

'''+s[end:]
# don't accidentally lose alternate ways of copy/export: new period handles them
# Replace welcome & duplicate hero and old metrics strip inside summary
start=s.index("      'summary': [")
end=s.index("      'next': [",start)
s=s[:start]+'''      'summary': [
        StudentMetricStrip(density:visual.density,metrics:[
          StudentMetric('عناصر مكتملة', '${summary['lessonsDone']??0} / ${summary['lessons']??0}',
            Icons.school_outlined,Colors.deepPurple,
            description:'الدروس المكتملة المحفوظة في تقدمك',
            onTap:()=>_showSources('العناصر المكتملة',_lessonRule,_completedLessonRows())),
          StudentMetric('مهام منجزة','${summary['tasksDone']??0} / ${summary['tasks']??0}',
            Icons.task_alt_rounded,Colors.teal,
            description:'المهام المنجزة من خطة الدراسة',
            onTap:()=>_showSources('المهام المنجزة',_taskRule,_doneTaskRows())),
          StudentMetric('مهام متأخرة','${summary['overdue']??0}',
            Icons.event_busy_outlined,Colors.deepOrange,
            onTap:()=>_showSources('المهام المتأخرة',_overdueRule,_overdueRows())),
          StudentMetric('تقييمات مسجلة','${summary['assessments']??0}',
            Icons.quiz_outlined,Colors.blue,
            onTap:()=>_showSources('التقييمات المسجلة',_assessmentRule,_assessmentRows())),
          StudentMetric('سلسلة الدراسة','$streak يوم',
            Icons.local_fire_department_outlined,Colors.orange,
            description:'أيام متتالية لها إنجاز مسجل، وليست أيامًا مخططة',
            onTap:()=>_showSources('سلسلة الدراسة',_streakRule,_doneTaskRows())),
        ]),
      ],
'''+s[end:]
# progress block
start=s.index("      'progress': [")
end=s.index("      'week': [",start)
s=s[:start]+'''      'progress': [
        StudentJourneyPanel(
          metrics:PremiumDashboardMetrics.fromRecords(
            nodes:_nodes,progress:_progress,plan:_plan,assessments:_assessments),
          showTrends:visual.showTrends,
          onLessons:()=>_showSources('الدروس المكتملة',_lessonRule,_completedLessonRows()),
          onTasks:()=>_showSources('المهام المنجزة',_taskRule,_doneTaskRows()),
          onAssessments:()=>_showSources('التقييمات المسجلة',_assessmentRule,_assessmentRows())),
      ],
'''+s[end:]
# week block
start=s.index("      'week': [")
end=s.index("      'resume': [",start)
s=s[:start]+'''      'week': [
        StudentPeriodInsights(events:allRecent,store:widget.store),
      ],
'''+s[end:]
# shortcuts block: visible settings condition and enriched card
start=s.index("      'shortcuts': [")
end=s.index("      'goals':",start)
s=s[:start]+'''      'shortcuts': [
        if(visual.showQuickAccess) StudentQuickAccess(
          visual:visual,onCustomize:_editShortcuts,
          actions:[
            for(final id in shortcutOrder)
              if(!shortcutHidden.contains(id) && (id!='search'||widget.onSearch!=null))
                (title:_shortcutLabel(id),icon:_shortcutIcon(id),
                  onTap:()=>_runShortcut(id),
                  tooltip:'افتح ${_shortcutLabel(id)} — للوصول إلى خدمة تعليمية مرتبطة بسجلاتك'),
          ]),
      ],
'''+s[end:]
# recent block
start=s.index("      'recent': [")
end=s.index("      'footer': [",start)
s=s[:start]+'''      'recent': [
        StudentRecentActivity(events:allRecent,kind:recentFilter,
          onKind:(value)=>setState(()=>recentFilter=value),
          onViewAll:_openFullActivity,limit:visual.activityLimit),
      ],
'''+s[end:]
# add example component near footer (clearly labeled)
s=s.replace("      'footer': [\n        const SizedBox(height: 10),",
"      'footer': [\n        const StudentExamplesPreview(),\n        const SizedBox(height: 10),",1)
# simplify appbar tooltip use edit layout still allowed
# Replace initial motivation and add toolbar & actual new hero
needle='''              LearnerMotivationBanner(done: done, total: total,
                weekly: DashboardFocus.weeklyTotal(weekCounts),
                overdue: overdueTasks.length, onAddTask: _addTask),
'''
replace='''              _personalizationControls(),
              StudentDashboardHero(
                title: settings.name.isEmpty ? 'مرحبًا بك في رحلة تعلمك 👋' :
                  'مرحبًا مجددًا، ${settings.name} 👋',
                message:LearnerMotivation.message(done:done,total:total,
                  weekly:DashboardFocus.weeklyTotal(weekCounts),
                  overdue:overdueTasks.length),
                done:done,total:total,onStart:_addTask),
'''
assert needle in s;s=s.replace(needle,replace,1)
# wide layout grouping default only: maintain current custom layout positions for users who changed them
needle='''    for (final section in DashboardLayout.visibleOnly(layout)) {
'''
replace='''    // The supplied screenshot: a main analytics canvas on the right and a
    // narrow quick-access/activity lane on the left (RTL). Only fresh/default
    // layouts use this preset; previously saved custom order is preserved.
    final visible=DashboardLayout.visibleOnly(layout);
    final orderedIds=[for(final row in visible) row['id'] as String];
    final defaultIds=[for(final row in DashboardLayout.defaults()) row['id'] as String];
    final referenceLayout=wide && orderedIds.length==defaultIds.length &&
      List.generate(defaultIds.length,(i)=>orderedIds[i]==defaultIds[i]).every((v)=>v);
    if(referenceLayout){
      out.addAll(blocks['summary']??const []);
      out.add(const SizedBox(height:12));
      out.add(Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(flex:3,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,
          children:[...blocks['progress']??const [],const SizedBox(height:12),
            ...blocks['week']??const []])),
        const SizedBox(width:14),
        SizedBox(width:300,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,
          children:[...blocks['shortcuts']??const [],const SizedBox(height:12),
            ...blocks['recent']??const []])),
      ]));
      for(final section in visible){
        final id=section['id'] as String;
        if(!{'summary','progress','week','shortcuts','recent'}.contains(id)){
          out.addAll(blocks[id]??const []);
        }
      }
      return out;
    }
    for (final section in DashboardLayout.visibleOnly(layout)) {
'''
assert needle in s;s=s.replace(needle,replace,1)
# remove old helper methods no longer needed
start=s.index('  Widget _weekLine(ThemeData theme) {')
end=s.index('  Widget _taskTile(',start)
s=s[:start]+s[end:]
# remove _stat method and line painter class (still check rest after)
start=s.index('  Widget _stat(String title, String value')
end=s.index('/// Connected week line',start)
s=s[:start]+''' }

'''+s[end:]
start=s.index('/// Connected week line')
end=s.index('class ',start+20) # first class after comment _WeekLinePainter
end2=s.index('class ',end+7) # next class, likely _... identify before deletion
s=s[:start]+s[end2:]
# remove unused _shownRecent, _progressRow etc later
p.write_text(s)
print('dashboard written lines:',len(s.splitlines()))
