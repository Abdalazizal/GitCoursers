#!/usr/bin/env python3
"""Structural checks for V3.86 only; does not compile or execute Dart."""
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

check('version V3.86', 'version: 3.86.0+86' in manifest)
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

for name,passed in checks:
    print(('PASS' if passed else 'FAIL') + ': ' + name)
print(f'{sum(ok for _,ok in checks)}/{len(checks)} structural checks — NOT Dart analysis, tests or runtime')
sys.exit(0 if all(ok for _,ok in checks) else 1)
