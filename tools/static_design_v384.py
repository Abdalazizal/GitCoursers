#!/usr/bin/env python3
"""Source-only checks for design delivery. Not a substitute for Dart analysis."""
from pathlib import Path
import zipfile, re, sys
root=Path(__file__).resolve().parents[1]
checks={}
def test(name, expr): checks[name]=bool(expr)
app=(root/'lib/app/appearance.dart').read_text()
nav=(root/'lib/features/home/catalog_navigation.dart').read_text()
hero=(root/'lib/features/home/widgets/academy_hero.dart').read_text()
home=(root/'lib/features/home/home_screen.dart').read_text()
quiz=(root/'lib/features/assessments/objective_quiz_screen.dart').read_text()
library=(root/'lib/features/library/library_studio_screen.dart').read_text()
knowledge=(root/'lib/features/knowledge/knowledge_studio_screen.dart').read_text()
stat_grid=(root/'lib/app/widgets/premium_stat_grid.dart').read_text()
metrics=(root/'lib/core/home/premium_dashboard_metrics.dart').read_text()
charts=(root/'lib/app/widgets/premium_analytics.dart').read_text()

test('four reference palettes',all(x in app for x in ['المرجع الزمردي الذهبي','المرجع الفحمي الذهبي','المرجع البنفسجي الليلي','المرجع الأزرق الملكي']))
test('preset darkness luminance-based', 'base.computeLuminance() < .18' in app)
test('new-install dark canvas and gold', '0xFF061B1E' in app and '0xFFEAC678' in app and 'ThemeMode mode = ThemeMode.dark;' in app)
test('theme tokens no fixed purple hero', 'heroStart: Color.lerp(bg, Color(seed)' in app)
test('preserves existing persisted settings','_restore();' in app and "store.read('appearance_v1')" in app)
test('searchable right side nav remains', 'CatalogPreferences.favorites' in nav and '_showDesigns' in nav and 'widget.onSelected(id)' in nav)
test('hero uses vector waves and semantic title','_AcademyWavePainter' in hero and 'child: Text(title' in hero)
test('home analytics wired to stored records','PremiumLearningAnalytics(data: PremiumDashboardMetrics.fromRecords(' in home and 'store.readRecords(StudyPlan.key)' in home)
test('source validity guard before dashboard charts','HomeSourceHealth.problems' in home and 'if (issues.isNotEmpty)' in home)
test('real weekly completion timestamps','DashboardActivity.completionsThisWeek' in metrics)
test('empty denominator not fake 0%', 'tasks == 0 ? null' in metrics and 'lessons == 0 ? null' in metrics)
test('specialist library metric panel is wired', 'PremiumStatGrid(items:' in library and 'PremiumDistributionChart(' in library)
test('specialist knowledge studio metric panel is wired', 'PremiumStatGrid(items:' in knowledge and 'editorDrafts.length' in knowledge)
test('distribution handles missing records safely', 'if (total == 0)' in stat_grid and 'لم تُضف مواد بعد' in stat_grid)
test('three chart types', all(x in charts for x in ['_RingPainter','_LinePainter','_CountBars']))
test('no fabricated charts when no data','لا توجد بيانات بعد' in charts and 'لا توجد سجلات بعد' in charts)
test('semantics for screen readers','Semantics(label:' in charts or 'Semantics(container:' in charts)
test('quiz analytics linked to persisted graded attempts','PremiumQuizAnalytics(questionCount: active, attempts: attempts)' in quiz)
test('quiz original behavior present','ObjectiveQuiz.grade(' in quiz and 'widget.store.writeRecordsBatch' in quiz)
test('responsive layout widths','width >= 960' in charts and 'width >= 1000' in charts)
test('Flutter tests authored',(root/'test/premium_design_v384_test.dart').is_file())
test('source package version updated','version: 3.84.0+84' in (root/'pubspec.yaml').read_text())
# Resolve relative imports in all new/edited Dart files.
changed=['lib/app/appearance.dart','lib/features/home/catalog_navigation.dart','lib/features/home/home_screen.dart',
  'lib/features/home/widgets/academy_hero.dart','lib/app/widgets/premium_analytics.dart',
  'lib/core/home/premium_dashboard_metrics.dart','lib/features/assessments/objective_quiz_screen.dart',
  'lib/features/library/library_studio_screen.dart',
  'lib/features/knowledge/knowledge_studio_screen.dart',
  'lib/app/widgets/premium_stat_grid.dart']
missing=[]
for relative in changed:
 f=root/relative
 for imp in re.findall(r"^import\s+'([^']+)'",f.read_text(),re.M):
  if imp.startswith(('../','./')) and not (f.parent/imp).resolve().is_file():
   missing.append(f'{relative}: {imp}')
test('all edited relative Dart imports resolve', not missing)

# A lightweight balanced delimiter scanner that excludes Dart comments and
# single/double/triple strings. It does not parse Dart syntax, deliberately.
def balanced(s):
 stack=[];i=0;n=len(s)
 while i<n:
  c=s[i]
  if s.startswith('//',i):
   j=s.find('\n',i+2);i=n if j<0 else j+1;continue
  if s.startswith('/*',i):
   j=s.find('*/',i+2);i=n if j<0 else j+2;continue
  if c in "'\"":
   token=c*3 if s.startswith(c*3,i) else c
   i+=len(token)
   while i<n:
    if s[i]=='\\':i+=2;continue
    if s.startswith(token,i):i+=len(token);break
    i+=1
   continue
  if c in '({[':stack.append(c)
  elif c in ')}]':
   if not stack or '({['[')}]'.index(c)]!=stack.pop():return False
  i+=1
 return not stack
for relative in changed:
 test('balanced delimiters: '+relative,balanced((root/relative).read_text()))

for label, ok in checks.items():print(('PASS' if ok else 'FAIL')+' | '+label)
if missing: print('Missing imports:',missing)
print('TOTAL',sum(checks.values()),'/',len(checks))
sys.exit(0 if all(checks.values()) else 1)
