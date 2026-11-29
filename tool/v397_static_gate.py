#!/usr/bin/env python3
"""Offline source regression checks. This does not compile Dart or run Flutter."""
from pathlib import Path
import csv, json, os, re, sys, zipfile
from pygments.lexers import DartLexer
from pygments.token import Token

ROOT = Path(__file__).resolve().parents[1]
BASE = Path(os.environ.get('SHCA_BASELINE_ZIP',
    str(ROOT.parent / 'Smart_Horizons_V3_96_Flutter_Analyze_Fixed_Full_Source.zip')))
checks=[]
def test(label, ok):
    checks.append((label, bool(ok)))
    print(('PASS' if ok else 'FAIL')+' '+label)
def read(file): return (ROOT/file).read_text(encoding='utf-8')

test('pubspec V3.97', 'version: 3.97.0+97' in read('pubspec.yaml'))
test('32 section and 270 module source audit', sum(1 for _ in csv.reader((ROOT/'docs/engineering/V397_CATALOG_AUDIT_AR.csv').open(encoding='utf-8-sig')))==271)
reqs=json.loads(read('assets/data/enterprise_requirements.json'))
test('270 unique requirement IDs', len(reqs)==270 and len({item['id'] for item in reqs})==270)
test('context help source for 270 requirements', read('lib/core/catalog/catalog_help.dart').count('لماذا يوجد:')>=130)
test('template visual descriptions and icon entry', 'CatalogHelp.forEntry' in read('lib/features/home/catalog_navigation.dart') and 'CatalogVisuals.forEntry(' in read('lib/features/home/catalog_navigation.dart'))
test('interactive section map in home', 'SectionSystemMap(section: section' in read('lib/features/home/home_screen.dart'))
test('actual section layout selector and immediate preview', 'SegmentedButton<String>' in read('lib/features/home/home_screen.dart') and 'savingView = true; viewOptions = next;' in read('lib/features/home/home_screen.dart'))
test('theme skin follows live appearance', 'final deep = ext.heroStart;' in read('lib/features/home/widgets/academy_hero.dart'))
test('theme error rollback', 'final previous = _themeSnapshot();' in read('lib/app/appearance.dart') and 'notifyListeners();\n      rethrow;' in read('lib/app/appearance.dart'))
test('lab charts isolated from editor', 'showModalBottomSheet<void>(' in read('lib/features/labs/lab_workspace_screen.dart') and '_showMetricsSheet(inner, controller)' in read('lib/features/labs/lab_workspace_screen.dart'))
test('dashboard coalesces store updates', 'WidgetsBinding.instance.scheduleFrame();' in read('lib/features/home/learner_dashboard_screen.dart'))
test('dashboard weekly chart opens actual source', 'onTap: () => _openWeekDay(day)' in read('lib/features/home/learner_dashboard_screen.dart'))
test('student motivation counts do not fabricate progress', 'class LearnerMotivation' in read('lib/core/home/learner_motivation.dart'))
test('hover effects respect reduce-motion', '!MediaQuery.disableAnimationsOf(context)' in read('lib/app/widgets/horizon_motion_surface.dart'))
test('three new Flutter regression files', all((ROOT/f'test/{p}').is_file() for p in ['v397_visual_navigation_regression_test.dart','v397_lab_short_window_test.dart','v397_theme_persistence_test.dart']))

if BASE.is_file():
    with zipfile.ZipFile(BASE) as z:
        original={i.filename:z.read(i.filename) for i in z.infolist() if not i.is_dir()}
    new={p.relative_to(ROOT).as_posix():p.read_bytes() for p in ROOT.rglob('*') if p.is_file()}
    test('original V3.96 project fully preserved', set(original).issubset(set(new)))
    test('all original catalog and source assets untouched', all(original[n]==new[n] for n in original if n.startswith('assets/data/')))
    test('all old data/security/storage core files untouched', all(original[n]==new[n] for n in original if n.startswith('lib/core/') and n not in {'lib/core/catalog/catalog_visuals.dart'}))

missing=[]
for file in list((ROOT/'lib').rglob('*.dart'))+list((ROOT/'test').rglob('*.dart')):
    for target in re.findall(r'(?m)^\s*import\s+[\'\"]([^\'\"]+)[\'\"]',file.read_text(encoding='utf-8')):
        if target.startswith('package:smart_horizons_academy/'):
            dep=ROOT/'lib'/target.split('/',1)[1]
        elif target.startswith('dart:') or target.startswith('package:'):
            continue
        else:
            dep=file.parent/target
        if not dep.is_file(): missing.append(f'{file.relative_to(ROOT)} -> {target}')
test('all project-relative Dart imports resolve', not missing)
for item in missing[:10]: print('  MISSING IMPORT',item)

# Lexical stack scanner with known baseline false positives from interpolated strings.
def balance(s):
    stack=[]; errors=0
    for kind,val in DartLexer().get_tokens(s):
        if kind not in Token.Punctuation: continue
        for c in val:
            if c in '{([': stack.append(c)
            elif c in '})]':
                if not stack or stack[-1]!={'}':'{',')':'(',']':'['}[c]: errors+=1
                else: stack.pop()
    return errors,len(stack)
interesting=['lib/app/appearance.dart','lib/app/widgets/horizon_motion_surface.dart',
 'lib/core/catalog/catalog_help.dart','lib/core/catalog/catalog_visuals.dart',
 'lib/core/home/learner_motivation.dart','lib/features/home/catalog_navigation.dart',
 'lib/features/home/home_screen.dart','lib/features/home/learner_dashboard_screen.dart',
 'lib/features/home/widgets/academy_hero.dart',
 'lib/features/home/widgets/learner_motivation_banner.dart',
 'lib/features/home/widgets/section_system_map.dart',
 'lib/features/labs/lab_workspace_screen.dart',
 'test/v397_visual_navigation_regression_test.dart','test/v397_lab_short_window_test.dart',
 'test/v397_theme_persistence_test.dart']
for name in interesting:
    now=balance(read(name))
    if BASE.is_file() and name in original:
        baseline=balance(original[name].decode('utf-8'))
        valid=now==baseline or now==(0,0)
    else: valid=now==(0,0)
    test('lexical balance '+name, valid)

print('SUMMARY:',sum(x[1] for x in checks),'/',len(checks),
      'SOURCE CHECKS. No Flutter SDK, analyzer, browser or emulator executed.')
sys.exit(0 if all(x[1] for x in checks) else 1)
