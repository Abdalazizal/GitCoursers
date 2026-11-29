#!/usr/bin/env python3
"""Conservative source audit. It is deliberately NOT a substitute for Flutter analyze."""
from pathlib import Path
from collections import Counter
import json, re, zipfile, sys
from pygments.lexers import DartLexer
from pygments.token import Token

root=Path(__file__).resolve().parents[1]
previous=Path('/mnt/data/Smart_Horizons_V3_99_Student_Dashboard_Flutter_Full_Source.zip')
checks={}
def verify(label,ok):
    checks[label]=bool(ok)
    print(('PASS' if ok else 'FAIL')+' '+label)

verify('V4.00 Flutter version', 'version: 4.0.0+100' in (root/'pubspec.yaml').read_text())
verify('design references included', len(list((root/'docs/design/approved_2026_11').glob('*.jpg')))==4)
verify('one navigation initState only', (root/'lib/features/home/catalog_navigation.dart').read_text().count('@override void initState()')==1)
appearance=(root/'lib/app/appearance.dart').read_text()
keys=re.findall(r"^\s+'([^']+)': \{'seed':", appearance, re.M)
verify('unique named presets', len(keys)==len(set(keys)))
verify('approved royal preset exists', "'المرجع الأزرق الملكي':" in appearance)
verify('new installation light and royal', 'ThemeMode mode = ThemeMode.light;' in appearance and 'int seed = 0xFF0875E8;' in appearance)
home=(root/'lib/features/home/home_screen.dart').read_text()
for phrase in ['onPopInvokedWithResult:', 'الرجوع إلى القسم السابق', 'الرئيسية — العودة فورًا', 'إعادة تحميل الأقسام من التخزين', 'kIsWeb ? Duration.zero', 'SectionViewDesigner(', 'التراجع عن آخر تخصيص محفوظ']:
    verify('navigation / designer '+phrase, phrase in home)
nav=(root/'lib/features/home/catalog_navigation.dart').read_text()
verify('3 selectable menu designs', all(x in nav for x in ["('classic'", "('royal'", "('minimal'"]))
verify('finite navigation tooltip', nav.count('TimedTooltip(')>=3)
calendar=(root/'lib/features/calendar/academic_calendar_screen.dart').read_text()
for phrase in ['CalendarProHero(', 'CalendarProMonth(', 'CalendarProAgenda(', 'bool advancedViews', 'تحديث التقويم من التخزين', 'البحث في المواعيد', 'دقيقة', 'حفظ الموعد', 'AcademicCalendar.conflicts(']:
    verify('calendar '+phrase,phrase in calendar)
verify('four optional preferences backwards-compatible', all(x in (root/'lib/core/catalog/section_view_preferences.dart').read_text() for x in ['showSearch', 'showMap', 'animateCards', 'cardShape', 'sortOrder']))
verify('section cancellation and save', all(x in (root/'lib/features/home/widgets/section_view_designer.dart').read_text() for x in ['إلغاء', 'حفظ التخصيص', 'تراجع عن التغييرات', 'استعادة الافتراضي']))
verify('mountain art shared', all((root/x).read_text().find('HorizonMountainPainter')>=0 for x in ['lib/features/home/widgets/academy_hero.dart', 'lib/features/calendar/widgets/calendar_pro_ui.dart']))
verify('test suite exists', (root/'test/v400_premium_navigation_calendar_test.dart').is_file())

# Relative and local-package source imports must resolve; no missing classes via filename.
imports=[]
for p in list((root/'lib').rglob('*.dart'))+list((root/'test').rglob('*.dart')):
    for ref in re.findall(r"^\s*import\s+['\"]([^'\"]+)['\"]",p.read_text(encoding='utf8'),re.M):
        if ref.startswith('package:smart_horizons_academy/'):
            target=root/'lib'/ref.split('/',1)[1]
        elif ref.startswith('package:') or ref.startswith('dart:'):
            continue
        else:target=p.parent/ref
        if not target.resolve().is_file():imports.append(f'{p.relative_to(root)} -> {ref}')
verify('local Dart imports valid',not imports)
if imports:print('Unresolved',imports[:15])

# Pygments is lexical only: verify balanced Dart brackets of changed/new Dart files.
with zipfile.ZipFile(previous) as z:
    old={n:z.read(n) for n in z.namelist() if not n.endswith('/')}
new={p.relative_to(root).as_posix():p.read_bytes() for p in root.rglob('*') if p.is_file()}
verify('all original V3.99 files preserved',set(old).issubset(new))
verify('old data unchanged', all(n not in new or v==new[n] for n,v in old.items() if n.startswith('assets/data/')))
verify('original lib/core business logic unchanged apart from section view prefs',
    all(n not in new or v==new[n] for n,v in old.items() if n.startswith('lib/core/') and n!='lib/core/catalog/section_view_preferences.dart'))
new_dart=[name for name in sorted(new) if name.endswith('.dart') and (name not in old or old[name]!=new[name])]
failed=[]
for name in new_dart:
    stack=[];bad=False
    for typ,value in DartLexer().get_tokens(new[name].decode('utf8')):
        if typ in Token.Punctuation:
            for ch in value:
                if ch in '([{':stack.append(ch)
                elif ch in ')]}':
                    if not stack or {'(': ')', '[': ']', '{': '}'}[stack[-1]] != ch:
                        bad=True
                        break
                    stack.pop()
            if bad:break
    if bad or stack:failed.append(name)
verify('balanced delimiters on changed Dart files ('+str(len(new_dart))+')',not failed)
if failed:print('Unbalanced',failed)
verify('new calendar and section tests present', (root/'test/v400_premium_navigation_calendar_test.dart').is_file())
seed=json.loads((root/'assets/data/sections_seed.json').read_text())
verify('original 15 seeded sections',len(seed['sections'])==15)
verify('original 270 enterprise requirements',len(json.loads((root/'assets/data/enterprise_requirements.json').read_text()))==270)
print('RESULT:',sum(checks.values()),'/',len(checks),'STATIC checks passed; NOT COMPILED, NOT EXECUTED WITH FLUTTER')
print('Baseline',len(old),'Project',len(new),'Changed',sum(old[n]!=new[n] for n in old),'New',len(set(new)-set(old)))
sys.exit(0 if all(checks.values()) else 1)
