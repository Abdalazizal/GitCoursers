#!/usr/bin/env python3
"""V3.85 structural evidence only; never asserts Dart compilation or UI execution."""
from pathlib import Path
import re, sys, xml.etree.ElementTree as ET
R=Path(__file__).resolve().parents[1]
files=['lib/app/appearance.dart', 'lib/app/widgets/horizon_surfaces.dart',
       'lib/features/labs/lab_workspace_screen.dart', 'lib/features/labs/lab_overview_banner.dart',
       'test/reference_visual_v385_test.dart']
s={n:(R/n).read_text(encoding='utf-8') for n in files}
checks={}
def check(k,c):checks[k]=bool(c)
check('version', 'version: 3.85.0+85' in (R/'pubspec.yaml').read_text())
check('nine image-matched themes', all(n in s[files[0]] for n in [
 'مرجع الاختبارات الملكي','مرجع المختبرات التقني','مرجع الملخصات المعرفي',
 'مرجع الإدارة المؤسسية','مرجع الرئيسية الذهبي','مرجع المساعد الذكي',
 'مرجع متابعة التقدم','مرجع قاعة التعلم','مرجع المكتبة الرقمية']))
check('old designs retained', all(n in s[files[0]] for n in [
 'المرجع الزمردي الذهبي','المرجع الفحمي الذهبي', 'Modern Dark']))
check('live theme miniature preview', 'miniature' in s[files[0]] and
       'CircleAvatar(radius: 5' in s[files[0]] and 'AnimatedContainer(' in s[files[0]])
check('wave canvas shared across sections', 'CustomPaint(' in s[files[1]] and
       'class _HorizonLightWaves extends CustomPainter' in s[files[1]])
check('color scheme drives hero waves', 'light: ext.accent' in s[files[1]] and
       'colors: [ext.heroStart, ext.heroEnd]' in s[files[1]])
check('lab banner hooked to real workspace', 'LabOverviewBanner(store: store)' in s[files[2]] and
       'Expanded(child: TabBarView' in s[files[2]])
check('lab values from local store', all(x in s[files[3]] for x in [
 'store.readRecords(CodeSolutions.key)', 'store.readRecords(LabWorkflow.attemptsKey)',
 'store.readRecords(LabWorkflow.submissionsKey)']))
check('lab state respects storage revision', 'store.revision' in s[files[3]])
check('lab chart uses counted outcomes', 'HorizonBarChart(items:' in s[files[3]] and
       "a['outcome'] == 'passed'" in s[files[3]] and 'حالات المحاولات' in s[files[3]])
check('small phones fallback', 'constraints.maxWidth >= 1120' in s[files[3]] and
       'Wrap(spacing: 8' in s[files[3]])
check('corrupt read does not fabricate statistics', 'تعذر قراءة إحصاءات المختبر' in s[files[3]])
check('tests authored', s[files[4]].count('test(')+s[files[4]].count('testWidgets(')>=2)
check('all nine references included', len(list((R/'docs/design_reference_v385').glob('*.png')))==9)
check('reference limitations documented', 'لا توجد مطابقة حرفية شاملة' in
       (R/'V3_85_REFERENCE_DESIGNS_DELIVERY_AR.md').read_text())
missing=[]
for p in (R/'lib').rglob('*.dart'):
    for relative in re.findall(r'''(?m)^import\s+['"](\.{1,2}/[^'"]+)['"]''',p.read_text(encoding='utf-8')):
        if not (p.parent/relative).is_file():missing.append((p,relative))
check('relative Dart imports resolve',not missing)
if missing: print('MISSING',missing[:10])
def balanced(src):
 stack=[];i=0;n=len(src);pairs={')':'(',']':'[','}':'{'}
 while i<n:
  if src.startswith('//',i):j=src.find('\n',i);i=n if j<0 else j+1;continue
  if src.startswith('/*',i):
   depth=1;i+=2
   while i<n and depth:
    if src.startswith('/*',i):depth+=1;i+=2
    elif src.startswith('*/',i):depth-=1;i+=2
    else:i+=1
   if depth:return False
   continue
  c=src[i]
  if c in ('"',"'"):
   delim=c*3 if src.startswith(c*3,i) else c
   i+=len(delim)
   while i<n:
    if src[i]=='\\':i+=2;continue
    if src.startswith(delim,i):i+=len(delim);break
    i+=1
   else:return False
   continue
  if c in '([{':stack.append(c)
  elif c in pairs and (not stack or stack.pop()!=pairs[c]):return False
  i+=1
 return not stack
for name in files:check('delimiter balance '+name,balanced(s[name]))
for k,v in checks.items():print(('PASS' if v else 'FAIL'),k)
print('STATIC RESULTS',sum(checks.values()),'/',len(checks),'(not Dart analysis or widget execution)')
sys.exit(0 if all(checks.values()) else 1)
