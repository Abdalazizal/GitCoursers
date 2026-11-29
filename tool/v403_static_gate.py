"""V4.03 source inspection only. This is not Flutter analyze/test."""
from pathlib import Path
import re
import sys
root=Path(__file__).resolve().parents[1]
read=lambda name:(root/name).read_text(encoding='utf-8')
core=read('lib/core/calendar/calendar_view_preferences.dart')
ui=read('lib/features/calendar/academic_calendar_screen.dart')
checks={
  'version 4.03':'version: 4.3.0+103' in read('pubspec.yaml'),
  'approved designs kept':len(list((root/'docs/design/approved_v401').glob('*.jpg')))==4,
  'preferences have dedicated new storage key':"calendar_view_preferences_v403" in core,
  'preferences decode malformed values safely':'catch (_)' in core and 'static CalendarViewPreferences decode' in core,
  'preferences do not edit event records':'AcademicCalendar.key' not in core,
  'view changes are saved': 'widget.store.write(CalendarViewPreferences.key, value.encode())' in ui,
  'view errors revert state': 'showMiniMap = previous.showMiniMap' in ui,
  'legacy calendar preference migrated':'widget.store.read(_calendarMiniMapKey)' in ui,
  'live date navigation':'Future<void> _jumpToDate()' in ui,
  'debounced search':'_searchDelay = Timer(' in ui,
  'occurrence expansion cached':'_occurrenceCache[key]' in ui,
  'cache invalidated when source loads':'events = rows; _occurrenceCache.clear()' in ui,
  'cache invalidated when source saves':'events = next; raw = widget.store.read(AcademicCalendar.key); _occurrenceCache.clear()' in ui,
  'date row view selectable':'CalendarViewControls(value: _view' in ui,
  'calendar cards data-based':'CalendarInsightStrip(upcoming: upcomingCount' in ui,
  'duplicate event uses create path':"case 'duplicate': _edit(null, false, event['type'] as String, event);" in ui,
  'duplicate action visible':"value: 'duplicate'" in ui,
  'old calendar model preserved':(root/'lib/core/calendar/academic_calendar.dart').is_file(),
  'widget and pure tests added':(root/'test/v403_calendar_view_preferences_test.dart').is_file(),
}
miss=[]
for f in (root/'lib').rglob('*.dart'):
 for ref in re.findall(r'^\s*import\s+[\'\"]([^\'\"]+)[\'\"]', f.read_text(), re.M):
  if ref.startswith('package:smart_horizons_academy/'):
   target=root/'lib'/ref.split('/',1)[1]
  elif ref.startswith('.'):
   target=f.parent/ref
  else:continue
  if not target.resolve().is_file():miss.append(str(f.relative_to(root))+': '+ref)
checks['imports resolve']=not miss
for name,ok in checks.items():print(('PASS ' if ok else 'FAIL ')+name)
if miss: print('\n'.join(miss[:10]))
print(f'{sum(checks.values())}/{len(checks)} source-only checks passed. Flutter SDK has NOT been run here.')
sys.exit(0 if all(checks.values()) else 1)
