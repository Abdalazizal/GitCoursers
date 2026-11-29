#!/usr/bin/env python3
"""Source-only design release checks, not Dart compiler/test execution."""
from pathlib import Path
import json, re, sys
ROOT = Path(__file__).resolve().parents[1]
read = lambda file: (ROOT/file).read_text()
checks=[]
def check(name, condition):checks.append((name,bool(condition)))

catalog=read('lib/features/home/catalog_insights_screen.dart')
assessment=read('lib/features/workspace/assessment_insights_screen.dart')
knowledge=read('lib/features/knowledge/knowledge_studio_screen.dart')
library=read('lib/features/library/library_studio_screen.dart')
charts=read('lib/app/widgets/reference_analytics.dart')
coach=read('lib/features/home/home_coach_screen.dart')
tests=read('test/reference_analytics_v390_widget_test.dart')
check('V3.90 manifest', 'version: 3.90.0+90' in read('pubspec.yaml'))
check('32 sections and 270 original/existing requirement records',
    len(json.loads(read('assets/data/sections_seed.json'))['sections'])==15 and
    len(json.loads(read('assets/data/enterprise_extension_catalog.json'))['sections'])==17 and
    len(json.loads(read('assets/data/enterprise_requirements.json')))==270)
check('responsive 3/2/1 analytic grid',
    'width >= 1130 ? 3 : width >= 675 ? 2 : 1' in charts)
check('donut chart is data driven',
    'class ReferenceDonutChart' in charts and 'metrics.fold<int>' in charts and
    'onSelect!(i)' in charts and 'لا توجد بيانات للرسم بعد' in charts)
check('bar chart uses supplied values not demo figures',
    'class ReferenceBarsChart' in charts and 'value: math.max(0, metrics[i].value) / peak' in charts)
check('trend chart exposes source data to selection',
    'class ReferenceTrendChart' in charts and 'widget.onSelect?.call(i)' in charts and
    'description' in charts and 'لا توجد نقاط مؤرخة' in charts)
check('charts and cards use theme tokens',
    'HorizonThemeExtension.of(context)' in charts and 'Theme.of(context)' in charts)
check('catalog figures sourced from CatalogInsights data',
    'CatalogInsights.summarize(sections, records)' in catalog and
    "summary['done'] as int" in catalog and 'ReferenceAnalyticsGrid' in catalog)
check('catalog statuses filter actual result list',
    "status = const ['new', 'active', 'done'][index]" in catalog and
    'CatalogInsights.search(sections, records' in catalog)
check('catalog section filter is driven by chart click',
    "filterSection = leadingSections[index]['id'].toString()" in catalog)
check('catalog content source taps navigate to real screens',
    all(s in catalog for s in ('KnowledgeStudioScreen(', 'LibraryStudioScreen(',
        'ProjectTrackerScreen(', 'AcademicCalendarScreen(')))
check('assessment chart separates self-report from graded attempts',
    'ReferenceDonutChart' in assessment and
    "objectiveAttempts.first" in assessment and
    'AssessmentTrends.timeline(history ?? []' in assessment)
check('assessment subject click discloses recorded samples',
    'samples.length' in assessment and 'weakSubjects[index]' in assessment)
check('knowledge charts derive from local records and filter existing list',
    'ReferenceAnalyticsGrid' in knowledge and
    "activeDocs.where((row) => KnowledgeStudio.statusOf(row) == state)" in knowledge and
    'status = KnowledgeStudio.statuses[index]' in knowledge and
    'folder = favoriteFolders[index].key' in knowledge)
check('library charts read actual persisted items and route to the selected type',
    'ReferenceAnalyticsGrid(children:' in library and
    'LibraryCatalog.types.keys.elementAt(index)' in library and
    'ReferenceDonutChart(' in library and 'ReferenceBarsChart(' in library and
    "e['archived'] != true && e['type'] == entry.key" in library)
check('knowledge navigation retains the original 10 tabs',
    "static const tabs = ['ملخصاتي', 'المحرر الغني'" in knowledge and
    'ReferenceQuickAction(' in knowledge)
check('previous invalid newline repaired',
    "subtitle: Text('${suggested[i]['reason']}\\nجلسة مقترحة:" in coach and
    "subtitle: Text('${suggested[i]['reason']}\nجلسة مقترحة:" not in coach)
check('new widget regression tests present',
    tests.count('testWidgets(')>=4 and 'setSurfaceSize' in tests)
check('reference-parity matrix documents remaining screens',
    '09_library.png' in read('docs/design/V390_SCREEN_PARITY_AR.md') and
    '05_home_mobile.png' in read('docs/design/V390_SCREEN_PARITY_AR.md') and
    (ROOT/'docs/design/V390_SCREEN_PARITY.csv').is_file())

# Check all relative project Dart imports of the changed files actually exist.
changed=['lib/app/widgets/reference_analytics.dart',
 'lib/features/home/catalog_insights_screen.dart',
 'lib/features/workspace/assessment_insights_screen.dart',
 'lib/features/knowledge/knowledge_studio_screen.dart',
 'lib/features/library/library_studio_screen.dart',
 'lib/features/home/home_coach_screen.dart',
 'test/reference_analytics_v390_widget_test.dart']
invalid=[]
for name in changed:
    file=ROOT/name
    for relative in re.findall(r"(?m)^import ['\"](\.{1,2}/[^'\"]+)['\"]", file.read_text()):
        if not (file.parent/relative).is_file():invalid.append((name,relative))
check('all edited-file relative imports resolve',not invalid)
if invalid: print('INVALID IMPORTS:',invalid)

# Small lexical balance check; NOT Dart syntax analysis. Ignores strings and
# comments so parentheses inside UI labels do not create false positives.
def balanced(code):
    stack=[];quote=None;triple=False;i=0;line=False;block=0
    matching={')':'(',']':'[','}':'{'}
    while i < len(code):
        ch=code[i];pair=code[i:i+2]
        if line:
            if ch=='\n':line=False
            i+=1;continue
        if block:
            if pair=='/*':block+=1;i+=2;continue
            if pair=='*/':block-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\':i+=2;continue
            if triple and code[i:i+3]==quote*3:quote=None;triple=False;i+=3;continue
            if not triple and ch==quote:quote=None;i+=1;continue
            if not triple and ch=='\n':return False
            i+=1;continue
        if pair=='//':line=True;i+=2;continue
        if pair=='/*':block=1;i+=2;continue
        if ch in "'\"":quote=ch;triple=code[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{':stack.append(ch)
        elif ch in matching:
            if not stack or stack.pop()!=matching[ch]:return False
        i+=1
    return not stack and quote is None and not block
for name in changed:check('lexical grouping '+name,balanced(read(name)))
for name,ok in checks:print(('PASS' if ok else 'FAIL') + ': '+name)
print(f'{sum(ok for _,ok in checks)}/{len(checks)} structural checks — NOT Flutter/Dart validation')
sys.exit(0 if all(v for _,v in checks) else 1)
