"""Source inspection only; does not replace Flutter SDK compilation."""
from pathlib import Path
from pygments.lexers import DartLexer
from pygments.token import Token
import re,sys
r=Path(__file__).resolve().parents[1]
t=lambda p:(r/p).read_text(encoding='utf-8')
checks={}
checks['new pubspec version']='version: 4.5.0+105' in t('pubspec.yaml')
home=t('lib/features/home/home_screen.dart')
checks['single section scroll viewport']='return CustomScrollView(' in home and 'SliverList.builder(' in home
checks['section grid lazily built']='return SliverGrid.builder(' in home and 'SliverLayoutBuilder(' in home
checks['no nested shrinkwrap section grid']='HorizonGridView.builder(shrinkWrap: true' not in home
checks['section customization retained']='_saveView(viewOptions.copyWith' in home and 'SectionViewDesigner(' in home
checks['real child open callback retained']='widget.onOpenChild(section, child)' in home
calendar=t('lib/features/calendar/academic_calendar_screen.dart')
checks['calendar reminder panel conditional']='if (_view.showReminderPanel) CalendarReminderStrip(' in calendar
checks['skip hidden reminder calculations']=': <CalendarReminder>[];' in calendar
checks['calendar empty state filter reset']='إزالة الفلاتر وعرض المواعيد' in calendar
prefs=t('lib/core/calendar/calendar_view_preferences.dart')
checks['calendar pref backward compatible']="object['showReminderPanel'] != false" in prefs
checks['calendar preference persisted']='showReminderPanel: showReminderPanel ?? this.showReminderPanel' in prefs
checks['controls toggle preference']='value.copyWith(showReminderPanel: v)' in t('lib/features/calendar/widgets/calendar_view_controls.dart')
checks['dedicated sliver regression test']=(r/'test/v405_section_grid_lazy_test.dart').is_file()
checks['reference designs retained']=len(list((r/'docs/design/approved_v401').glob('*.jpg')))==4
# Ensure every local project Dart import points to an existing source.
missing=[]
for p in list((r/'lib').rglob('*.dart'))+list((r/'test').rglob('*.dart')):
 for ref in re.findall(r'^\s*import\s+[\'"]([^\'"]+)[\'"]',p.read_text(encoding='utf-8'),re.M):
  if ref.startswith('package:smart_horizons_academy/'):
   dest=r/'lib'/ref.split('/',1)[1]
  elif ref.startswith('.'):
   dest=p.parent/ref
  else:continue
  if not dest.resolve().is_file():missing.append((p,ref))
checks['local dart imports resolve']=not missing
for name in ['lib/features/home/home_screen.dart','lib/features/calendar/academic_calendar_screen.dart','lib/core/calendar/calendar_view_preferences.dart','lib/features/calendar/widgets/calendar_view_controls.dart','test/v403_calendar_view_preferences_test.dart','test/v405_section_grid_lazy_test.dart']:
 stack=[];err=[]
 for token,value in DartLexer().get_tokens(t(name)):
  if token in Token.Punctuation:
   for c in value:
    if c in '([{':stack.append(c)
    elif c in ')]}':
     if not stack or stack[-1] != {')':'(', ']':'[', '}':'{'}[c]:err.append(c)
     else:stack.pop()
 checks['balanced source tokens '+name]=not stack and not err
for name,ok in checks.items():print(('PASS' if ok else 'FAIL')+' '+name)
print(f'{sum(checks.values())}/{len(checks)} source checks; Flutter compiler NOT RUN.')
if missing:print('missing imports',missing[:10])
sys.exit(0 if all(checks.values()) else 1)
