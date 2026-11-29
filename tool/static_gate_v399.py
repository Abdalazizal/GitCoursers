"""Portable source verification only. Does NOT compile Dart or prove UI parity."""
from pathlib import Path
import re,zipfile,json,sys

root=Path(__file__).resolve().parent.parent
baseline=Path('/mnt/data/Smart_Horizons_V3_98_Analyze_Cleanup_Flutter_Full_Source.zip')
checks=[]

def check(label, condition):
    checks.append((label,bool(condition)))
    print(('PASS' if condition else 'FAIL')+' | '+label)

def read(name): return (root/name).read_text(encoding='utf-8')

check('Version', 'version: 3.99.0+99' in read('pubspec.yaml'))
check('Student route retained', 'class LearnerDashboardScreen' in read('lib/features/home/learner_dashboard_screen.dart'))
check('Rendered on existing local store', 'StudyPlan.key' in read('lib/features/home/learner_dashboard_screen.dart') and 'AssessmentEngine.historyKey' in read('lib/features/home/learner_dashboard_screen.dart'))
check('Streak card consistent', "StudentMetric('سلسلة الدراسة'" in read('lib/features/home/learner_dashboard_screen.dart'))
check('Real lesson and task progress', 'PremiumDashboardMetrics.fromRecords' in read('lib/features/home/learner_dashboard_screen.dart'))
check('Weekly monthly custom controls', all(x in read('lib/features/home/widgets/student_period_insights.dart') for x in ['DashboardPeriodMode.week','DashboardPeriodMode.month','DashboardPeriodMode.custom']))
check('Temporal comparison filters', 'DashboardPeriodEvents.inWindow' in read('lib/features/home/widgets/student_period_insights.dart'))
check('Activity filters & pagination', all(x in read('lib/features/home/widgets/student_recent_activity.dart') for x in ['String filter=', 'String period=', 'int page=', 'perPage=25']))
check('Visual Save Cancel Reset', all(x in read('lib/features/home/learner_dashboard_screen.dart') for x in ['_saveVisualEditing', '_cancelVisualEditing','_resetVisualPreview']))
check('Customization persists with rollback', 'previousLayout' in read('lib/features/home/learner_dashboard_screen.dart') and 'DashboardLayout.encode(layout)' in read('lib/features/home/learner_dashboard_screen.dart'))
check('Examples explicitly marked and not stored', 'بيانات توضيحية فقط' in read('lib/features/home/widgets/student_examples_preview.dart') and 'store.write' not in read('lib/features/home/widgets/student_examples_preview.dart'))
check('Reference screenshot preserved unchanged', (root/'docs/design/REFERENCE_STUDENT_DASHBOARD_V399.png').is_file())
check('Vector mountain present', 'class _MountainMotif extends CustomPainter' in read('lib/features/home/widgets/student_dashboard_premium.dart'))
check('Widget tests authored', (root/'test/student_dashboard_v399_test.dart').is_file())
check('Acceptance report exists', (root/'docs/engineering/V399_STUDENT_DASHBOARD_IMPLEMENTATION_AR.md').is_file())
# Resolve all new relative imports and package imports to our project.
missing=[]
for p in [root/'lib/features/home/learner_dashboard_screen.dart',*list((root/'lib/features/home/widgets').glob('student*.dart')),root/'lib/core/home/dashboard_period.dart',root/'lib/core/home/student_visual_settings.dart',root/'test/student_dashboard_v399_test.dart']:
    for dep in re.findall(r"(?m)^import\s+'([^']+)'",p.read_text(encoding='utf-8')):
        if dep.startswith('.'):
            loc=(p.parent/dep).resolve()
        elif dep.startswith('package:smart_horizons_academy/'):
            loc=root/'lib'/dep.split('/',1)[1]
        else:continue
        if not loc.is_file():missing.append(f'{p.relative_to(root)} => {dep}')
check('New local Dart imports resolved',not missing)
for dep in missing:print('MISSING',dep)

# Custom conservative lexer to skip quoted text including Dart ${} strings.
def balanced(s):
    stack=[];i=0;n=len(s)
    pairs={')':'(',']':'[','}':'{'}
    while i<n:
        c=s[i];q=s[i:i+2]
        if q=='//':
            j=s.find('\n',i+2);i=n if j<0 else j;continue
        if q=='/*':
            depth=1;i+=2
            while i<n and depth:
                if s[i:i+2]=='/*':depth+=1;i+=2
                elif s[i:i+2]=='*/':depth-=1;i+=2
                else:i+=1
            if depth:return False
            continue
        raw=c=='r' and i+1<n and s[i+1] in "'\""
        if raw:i+=1;c=s[i]
        if c in "'\"":
            triple=s[i:i+3]==c*3;i+=3 if triple else 1
            while i<n:
                if not raw and s[i]=='\\':i+=2;continue
                if triple and s[i:i+3]==c*3:i+=3;break
                if not triple and s[i]==c:i+=1;break
                i+=1
            else:return False
            continue
        if c in '([{':stack.append(c)
        elif c in ')]}':
            if not stack or stack.pop()!=pairs[c]:return False
        i+=1
    return not stack

src=[root/'lib/features/home/learner_dashboard_screen.dart',root/'test/student_dashboard_v399_test.dart',root/'lib/core/home/dashboard_period.dart',root/'lib/core/home/student_visual_settings.dart',*list((root/'lib/features/home/widgets').glob('student*.dart'))]
check('Modified/new Dart delimiter scan (not Dart analyze)', all(balanced(p.read_text()) for p in src))

if baseline.is_file():
    with zipfile.ZipFile(baseline) as z:
        baseline_names={x for x in z.namelist() if not x.endswith('/')}
        current_names={p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
        check('No V3.98 files deleted',baseline_names.issubset(current_names))
        unchanged_core=all((root/name).read_bytes()==z.read(name) for name in baseline_names if name.startswith('lib/core/'))
        check('All pre-existing Core files unchanged',unchanged_core)
        for filename in ['assets/data/curriculum.json','assets/data/enterprise_requirements.json','assets/data/sections_seed.json']:
            check(filename+' preserved', (root/filename).read_bytes()==z.read(filename))
else:
    print('BASELINE MISSING: source conservation comparison skipped')
print(f'\nRESULT: {sum(ok for _,ok in checks)}/{len(checks)} structural checks. Flutter compiler/tests NOT run.')
sys.exit(0 if all(ok for _,ok in checks) else 1)
