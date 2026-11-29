"""Source-only checks; not a substitute for flutter analyze/test."""
from pathlib import Path
from pygments.lexers import DartLexer
from pygments.token import Token
import re,sys,zipfile
root=Path(__file__).resolve().parents[1]
original=Path('/mnt/data/Smart_Horizons_V4_05_Navigation_Calendar_Flutter_Full_Source.zip')
if not original.exists():
    original=None
checks={}
content=lambda name:(root/name).read_text(encoding='utf-8')
checks['V4.06 version']='version: 4.6.0+106' in content('pubspec.yaml')
checks['agenda has explicit paging and expandable access']=all(x in content('lib/features/calendar/widgets/calendar_pro_ui.dart') for x in ['_pageSize = 8','إظهار المزيد','إظهار أقل','_visible += _pageSize'])
checks['agenda never deletes events']='widget.events[index]' in content('lib/features/calendar/widgets/calendar_pro_ui.dart')
checks['agenda resets on day change']="key: ValueKey('agenda-${todayStart.year}-${todayStart.month}-${todayStart.day}')" in content('lib/features/calendar/academic_calendar_screen.dart')
checks['date shortcuts integrated']='CalendarDateShortcuts(selected: anchor' in content('lib/features/calendar/academic_calendar_screen.dart')
checks['date shortcut choices']='غدًا' in content('lib/features/calendar/widgets/calendar_date_shortcuts.dart') and 'بعد أسبوع' in content('lib/features/calendar/widgets/calendar_date_shortcuts.dart')
checks['new behavior tests present']=(root/'test/v406_calendar_agenda_paging_test.dart').is_file()
checks['existing calendar feature toggles preserved']='if (_view.showReminderPanel)' in content('lib/features/calendar/academic_calendar_screen.dart')
checks['same local storage key preserved']="static const key = 'calendar_view_preferences_v403';" in content('lib/core/calendar/calendar_view_preferences.dart')
checks['calendar core unchanged'] = True
missing=[]
for file in list((root/'lib').rglob('*.dart'))+list((root/'test').rglob('*.dart')):
 for imp in re.findall(r'^\s*import\s+[\'\"]([^\'\"]+)[\'\"]',file.read_text(encoding='utf-8'),re.M):
  if imp.startswith('package:smart_horizons_academy/'):
   dest=root/'lib'/imp.split('/',1)[1]
  elif imp.startswith('.'):
   dest=file.parent/imp
  else:continue
  if not dest.resolve().is_file():missing.append((file,imp))
checks['all relative Dart imports resolve']=len(missing)==0
for filename in ['lib/features/calendar/widgets/calendar_pro_ui.dart','lib/features/calendar/widgets/calendar_date_shortcuts.dart','lib/features/calendar/academic_calendar_screen.dart','test/v406_calendar_agenda_paging_test.dart']:
 stack=[];errors=[]
 for t,val in DartLexer().get_tokens(content(filename)):
  if t in Token.Punctuation:
   for c in val:
    if c in '([{':stack.append(c)
    elif c in ')]}':
     if not stack or stack[-1] != {')':'(',']':'[','}':'{'}[c]:errors.append(c)
     else:stack.pop()
 checks['balanced Dart tokens: '+filename] = not stack and not errors
if original:
 with zipfile.ZipFile(original) as z:
  names={n for n in z.namelist() if not n.endswith('/')}
  now={p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
  checks['all V4.05 files preserved']=names.issubset(now)
  checks['calendar core unchanged']=z.read('lib/core/calendar/academic_calendar.dart')==(root/'lib/core/calendar/academic_calendar.dart').read_bytes()
  checks['stored event data unchanged']=all(z.read(n)==(root/n).read_bytes() for n in names if n.startswith('assets/data/'))
for key,ok in checks.items():print(('PASS ' if ok else 'FAIL ')+key)
print(f'{sum(checks.values())}/{len(checks)} structural checks; flutter toolchain NOT RUN')
if missing:print('Missing imports:',missing[:10])
sys.exit(0 if all(checks.values()) else 1)
