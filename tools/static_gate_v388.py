#!/usr/bin/env python3
"""Structural checks for V3.88 only; does not compile or execute Dart."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
checks = []

def check(name, condition):
    checks.append((name, bool(condition)))

engine_path = ROOT / 'lib/core/academy/curriculum_restore_guard.dart'
ui_path = ROOT / 'lib/features/academy/curriculum_studio_screen.dart'
test_path = ROOT / 'test/curriculum_restore_guard_v382_test.dart'
engine = engine_path.read_text()
ui = ui_path.read_text()
test_source = test_path.read_text()
manifest = (ROOT / 'pubspec.yaml').read_text()
requirements = json.loads((ROOT / 'assets/data/enterprise_requirements.json').read_text())
original = json.loads((ROOT / 'assets/data/sections_seed.json').read_text())
expanded = json.loads((ROOT / 'assets/data/enterprise_extension_catalog.json').read_text())

check('version V3.88', 'version: 3.88.0+88' in manifest)
check('all 270 requirement IDs remain', len(requirements) == 270 and
      len({r['id'] for r in requirements}) == 270)
check('15 original + 17 extra sections remain', len(original['sections']) == 15
      and len(expanded['sections']) == 17)
check('standalone restore preview with explicit blocking',
      all(x in engine for x in ('class CurriculumRestorePreview', 'canRestore',
      'blockers.add(', 'AcademyCurriculum.validateAll', 'removedIds',
      'changedIds', 'warnings.add(')))
check('learner links include progress/reading/attachments/summary/questions/attempts',
      all(x in engine for x in ('تقدم الدراسة', 'القراءة والملاحظات',
        'مرفقات الدروس', 'ملخصات مرتبطة', 'أسئلة مرتبطة',
        'محاولات الاختبارات المحفوظة')))
check('restore confirmation disabled when blocked',
      'preview.canRestore && preview.hasChanges' in ui)
check('restore shows impact counts and block reasons',
      'preview.removedIds.length' in ui and 'preview.blockers' in ui)
check('guarded compare-and-set of dependent resources',
      'expectedUnchanged: originalRaw' in ui and '...expectedUnchanged' in ui)
check('invalid dependent data refuses operation',
      'ExtendedBackupValidation.validate(ObjectiveQuiz.attemptsKey' in ui and
      'LessonAttachments.validate' in ui and 'KnowledgeStudio.validate' in ui)
check('focused unit tests committed',
      test_source.count("  test('") >= 10 and 'expect(preview.canRestore' in test_source)

missing_imports=[]
for file in (ROOT/'lib').rglob('*.dart'):
    for dep in re.findall(r'''(?m)^import ['"](\.{1,2}/[^'"]+)['"]''', file.read_text()):
        if not (file.parent/dep).is_file():
            missing_imports.append((file,dep))
check('all lib relative Dart imports exist', not missing_imports)
if missing_imports:
    print('Missing imports:',missing_imports[:8])

# Simplified lexical delimiter scanner; deliberately not called a Dart parser.
def delimiters_ok(source):
    stack=[]; i=0; comment_depth=0; line=False; quote=None; triple=False
    matching={')':'(',']':'[','}':'{'}
    while i<len(source):
        pair=source[i:i+2]; ch=source[i]
        if line:
            if ch=='\n': line=False
            i+=1;continue
        if comment_depth:
            if pair=='/*': comment_depth+=1;i+=2;continue
            if pair=='*/': comment_depth-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\': i+=2;continue
            if triple and source[i:i+3]==quote*3:
                quote=None;triple=False;i+=3;continue
            if not triple and ch==quote: quote=None;i+=1;continue
            if not triple and ch=='\n': return False
            i+=1;continue
        if pair=='//': line=True;i+=2;continue
        if pair=='/*': comment_depth=1;i+=2;continue
        if ch in "'\"": quote=ch;triple=source[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{': stack.append(ch)
        elif ch in matching:
            if not stack or stack.pop()!=matching[ch]: return False
        i+=1
    return not (stack or quote or comment_depth)
for file in [engine_path,ui_path,test_path]:
    check('lexical balance '+str(file.relative_to(ROOT)),
          delimiters_ok(file.read_text()))

visual = (ROOT/'lib/app/widgets/dashboard_visual_scope.dart').read_text()
quizchart = (ROOT/'lib/app/widgets/premium_analytics.dart').read_text()
quizscreen = (ROOT/'lib/features/assessments/objective_quiz_screen.dart').read_text()
knowledge = (ROOT/'lib/features/knowledge/knowledge_studio_screen.dart').read_text()
labs = (ROOT/'lib/features/labs/lab_workspace_screen.dart').read_text()
enterprise = (ROOT/'lib/features/enterprise/enterprise_portfolio_screen.dart').read_text()
charts = (ROOT/'lib/app/widgets/premium_stat_grid.dart').read_text()
check('local visual preferences with separate named scopes',
  "dashboard_visual_preferences_v1" in visual and 'scopes =' in visual)
check('stored preferences validated and guarded against stale writes',
  'final errors = validate(records)' in visual and 'expectedRaw:' in visual and
  'widget.store.writeRecordsBatch' in visual)
check('quiz chart maps point to source corrected attempt object',
  'scored.add((entry, number.round()))' in quizchart and
  'onAttemptSelected!(filtered[index].$1)' in quizchart)
check('quiz chart supports data window and bounded history',
  'recent == 0 ? 120 : recent' in quizchart and
  'onAttemptSelected: (attempt)' in quizscreen)
check('knowledge analytics open actual specialist tabs',
  "scope: 'knowledge'" in knowledge and 'onSelected: (index)' in knowledge)
check('lab has RTL-wide navigation rail and same content tabs',
  'NavigationRail(' in labs and 'DefaultTabController.of(inner)' in labs
  and "scope: 'labs'" in labs)
check('enterprise dashboard displays only measured local requirement statuses',
  "scope: 'enterprise'" in enterprise and 'RequirementTracker.counts' in enterprise
  and 'onCategorySelected: (index)' in enterprise)
check('chart card and distribution have keyboard accessible callbacks',
  'onCategorySelected' in charts and 'onSelected' in charts and 'Semantics(button:' in charts)
check('new unit/widget tests written',
  (ROOT/'test/visual_dashboards_v386_test.dart').read_text().count('test(') +
  (ROOT/'test/visual_dashboards_v386_test.dart').read_text().count('testWidgets(') >= 5)
for file in [
  'lib/app/widgets/dashboard_visual_scope.dart',
  'lib/app/widgets/premium_analytics.dart',
  'lib/app/widgets/premium_stat_grid.dart',
  'lib/features/assessments/objective_quiz_screen.dart',
  'lib/features/knowledge/knowledge_studio_screen.dart',
  'lib/features/labs/lab_workspace_screen.dart',
  'lib/features/enterprise/enterprise_portfolio_screen.dart',
  'test/visual_dashboards_v386_test.dart',
]:
  check('lexical balance '+file,delimiters_ok((ROOT/file).read_text()))


# V3.87: 32-section personal layouts and drill-downs, without altering the
# shared catalog, learner metrics, or existing Hive keys.
views = (ROOT/'lib/core/catalog/section_view_preferences.dart').read_text()
home = (ROOT/'lib/features/home/home_screen.dart').read_text()
backup = (ROOT/'lib/core/storage/extended_backup_validation.dart').read_text()
workspace = (ROOT/'lib/features/workspace/study_workspace.dart').read_text()
bars = (ROOT/'lib/app/widgets/horizon_charts.dart').read_text()
home_module = (ROOT/'lib/features/home/home_module_screen.dart').read_text()
checks_v387 = [
 ('personal section settings own key and bounded schema',
    'section_view_preferences_v1' in views and 'maxSections = 256' in views and
    'seen.add(id)' in views and 'row.keys.any' in views),
 ('all built-in sections and new local sections support personal layouts',
    r'^section_\d{2}$' in views and r'^custom_\d{1,24}$' in views),
 ('layout overrides grid/list, density, columns, descriptions',
    all(x in home for x in ('viewOptions.layout', 'viewOptions.density',
          'viewOptions.columns', 'viewOptions.showDetails', 'effectiveLayout',
          'columnSetting'))),
 ('personal display adjustments are protected from stale overwrites',
    'expectedRaw: {SectionViewPreferences.key: raw}' in home and
    'SectionViewPreferences.upsert(rows' in home and
    'تم تغيير تخصيص القسم' in home),
 ('adaptive card dimensions enforce minimum tappable extent',
    'cardHeight * .82' in home and '94.0' in home and '108.0' in home),
 ('portable backup and restore include validated personal layouts',
    'SectionViewPreferences.key: widget.store.readRecords' in workspace and
    'SectionViewPreferences.key, DashboardVisualPrefs.key' in workspace and
    'SectionViewPreferences.validate(records)' in backup),
 ('existing visual analytics preferences are backup validated',
    'DashboardVisualPrefs.validate(records)' in backup),
 ('source-data chart supports optional tap callback',
    'onSelected!(index)' in bars and 'Semantics(button:' in bars and
    'LayoutBuilder' in bars),
 ('urgent tasks chart filters to existing overdue/upcoming records',
    "if (index == 0) setState(() => urgentStatus = 'overdue')" in home_module and
    "if (index == 1) setState(() => urgentStatus = 'upcoming')" in home_module),
 ('regression unit and widget tests added',
    (ROOT/'test/section_view_preferences_v387_test.dart').read_text().count('test(') >= 4 and
    (ROOT/'test/section_view_preferences_v387_test.dart').read_text().count('testWidgets(') >= 2),
]
checks.extend(checks_v387)
for file in ['lib/core/catalog/section_view_preferences.dart',
    'lib/core/storage/extended_backup_validation.dart',
    'lib/features/workspace/study_workspace.dart',
    'lib/features/home/home_screen.dart',
    'lib/app/widgets/horizon_charts.dart',
    'test/section_view_preferences_v387_test.dart']:
    check('lexical balance '+file, delimiters_ok((ROOT/file).read_text()))

# V3.88: upgraded local content pages with actual data-bound charts,
# responsive card layout and persistence using the original V3.87 schema.
section_content=(ROOT/'lib/features/home/section_content_screen.dart').read_text()
new_tests=(ROOT/'test/section_content_visual_v388_test.dart').read_text()
check('fallback content screen keeps live repository key and guarded content writes',
  "'section_content_" in section_content and
  'expectedRaw: {keyName: _loadedRaw}' in section_content)
check('generic content pages reuse stored section preferences rather than new schema',
  'SectionViewPreferences.read(' in section_content and
  'SectionViewPreferences.upsert(' in section_content and
  'expectedRaw: {SectionViewPreferences.key: raw}' in section_content)
check('records render a responsive grid or accessible list',
  'GridView.builder' in section_content and 'HorizonListView.builder' in section_content and
  'constraints.maxWidth' in section_content and 'viewOptions.density' in section_content)
check('chart is derived from real statuses and offers record drill down',
  'HorizonBarChart(items:' in section_content and
  "current.where((e) => e['status'] == 'done')" in section_content and
  "current.where((e) => e['status'] == 'new')" in section_content and
  "filter = const ['new', 'active', 'done'][index]" in section_content)
check('compact-phone controls scroll independently and descriptions can be hidden',
  'SingleChildScrollView(child: Padding(' in section_content and
  'maxHeight: MediaQuery.sizeOf(context).height * .50' in section_content and
  'if (viewOptions.showDetails)' in section_content)
check('saved layouts include grid, list, density, columns and detail toggles',
  all(x in section_content for x in ("case 'grid':", "case 'list':",
      "case 'airy':", "case 'ultra':", "case 'three':", "case 'details':",
      "case 'reset':")))
check('integration widget tests written for real Hive data and actual chart filter',
  'SectionContentScreen(' in new_tests and
  'SectionViewPreferences.read(' in new_tests and
  "expect(find.text('ملخص ب'), findsOneWidget)" in new_tests)
check('V3.88 Dart delimiter integrity for edited and tested widgets',
  delimiters_ok(section_content) and delimiters_ok(new_tests))
for name,passed in checks:
    print(('PASS' if passed else 'FAIL') + ': ' + name)
print(f'{sum(ok for _,ok in checks)}/{len(checks)} structural checks — NOT Dart analysis, tests or runtime')
sys.exit(0 if all(ok for _,ok in checks) else 1)
