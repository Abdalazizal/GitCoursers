"""Source-only checks; no claim of Dart compilation or visual comparison."""
from pathlib import Path
import re, sys, zipfile
root=Path(__file__).resolve().parents[1]
read=lambda name:(root/name).read_text(encoding='utf-8')
checks={
 'version':'version: 4.2.0+102' in read('pubspec.yaml'),
 'approved references preserved':len(list((root/'docs/design/approved_v401').glob('*.jpg')))==4,
 'calendar priorities and meeting modes':all(s in read('lib/core/calendar/academic_calendar.dart') for s in ('priorities =','meetingModes =','labelColors =')),
 'old appointment records remain valid':"row.containsKey('priority')" in read('lib/core/calendar/academic_calendar.dart'),
 'priority saved on new appointments':"priority: result['priority'] as String" in read('lib/features/calendar/academic_calendar_screen.dart'),
 'priority preserved when editing':"'priority': result['priority']" in read('lib/features/calendar/academic_calendar_screen.dart'),
 'priority filter linked to list':"priorityFilter == 'all'" in read('lib/features/calendar/academic_calendar_screen.dart'),
 'meeting filter linked to list':"meetingFilter == 'all'" in read('lib/features/calendar/academic_calendar_screen.dart'),
 'clear filter control':"const Text('مسح الفلاتر')" in read('lib/features/calendar/academic_calendar_screen.dart'),
 'saved event color drives timeline':"final userColor = event['labelColor']" in read('lib/features/calendar/widgets/calendar_pro_ui.dart'),
 'back shortcuts':"LogicalKeyboardKey.escape" in read('lib/features/home/home_screen.dart'),
 'repaint boundary of section content':"RepaintBoundary(child: KeyedSubtree(" in read('lib/features/home/home_screen.dart'),
 'calendar tests':"خصائص المواعيد الجديدة تعمل" in read('test/academic_calendar_test.dart'),
}
miss=[]
for f in (root/'lib').rglob('*.dart'):
 for ref in re.findall(r'^\s*import\s+[\'\"]([^\'\"]+)[\'\"]',f.read_text(),re.M):
  if ref.startswith('package:smart_horizons_academy/'):
   target=root/'lib'/ref.split('/',1)[1]
  elif ref.startswith('.'):
   target=f.parent/ref
  else:continue
  if not target.resolve().is_file():miss.append(str(f.relative_to(root))+': '+ref)
checks['local imports resolve']=not miss
for k,v in checks.items():print(('PASS' if v else 'FAIL'),k)
if miss:print(miss[:15])
print(f'PASS {sum(checks.values())}/{len(checks)} source checks; NOT FLUTTER COMPILED')
raise SystemExit(0 if all(checks.values()) else 1)
