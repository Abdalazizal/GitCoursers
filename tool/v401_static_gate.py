"""Read-only source integrity gate. Not Dart compiler or Flutter runtime."""
from pathlib import Path
import re
import sys
ROOT=Path(__file__).resolve().parent.parent
read=lambda p:(ROOT/p).read_text(encoding='utf8')
checks={
    'V4.01 version':'version: 4.1.0+101' in read('pubspec.yaml'),
    'section graph is built on request':'if (_systemMapExpanded) SectionSystemMap(' in read('lib/features/home/home_screen.dart'),
    'section graph collapse on navigation':'_systemMapExpanded = false;' in read('lib/features/home/home_screen.dart'),
    'real names in customizer':'systemNames:' in read('lib/features/home/home_screen.dart'),
    'three preview devices':"('desktop','كمبيوتر'),('tablet','تابلت'),('phone','هاتف')" in read('lib/features/home/widgets/section_view_designer.dart'),
    'undo customizer':'void undoDraft()' in read('lib/features/home/widgets/section_view_designer.dart'),
    'cancel draft':'إلغاء التعديلات الحالية' in read('lib/features/home/widgets/section_view_designer.dart'),
    'reverse title sorting':"viewOptions.sortOrder == 'reverse'" in read('lib/features/home/home_screen.dart'),
    'hero visibility option':"viewOptions.showHero" in read('lib/features/home/home_screen.dart'),
    'legacy rows can omit hero':"row['showHero'] as bool? ?? true" in read('lib/core/catalog/section_view_preferences.dart'),
    'hero included in equality':'showHero == other.showHero' in read('lib/core/catalog/section_view_preferences.dart'),
    'calendar month navigation':'onMonthChanged' in read('lib/features/calendar/widgets/calendar_pro_ui.dart'),
    'calendar month wired':'onMonthChanged: (date) => setState' in read('lib/features/calendar/academic_calendar_screen.dart'),
    'calendar event rows from records':'_CalendarEventTile(event: event' in read('lib/features/calendar/widgets/calendar_pro_ui.dart'),
    'calendar search clear':'_searchController.clear()' in read('lib/features/calendar/academic_calendar_screen.dart'),
    'calendar appointment hero':'إضافة موعد جديد' in read('lib/features/calendar/academic_calendar_screen.dart') and 'Color(0xFF053A81)' in read('lib/features/calendar/academic_calendar_screen.dart'),
    'section tests present':(ROOT/'test/v401_section_calendar_interactions_test.dart').exists(),
    'four references preserved':len(list((ROOT/'docs/design/approved_v401').glob('*.jpg')))==4,
}
missing=[]
for file in (ROOT/'lib').rglob('*.dart'):
    for ref in re.findall(r'^\s*import\s+[\'\"]([^\'\"]+)[\'\"]',file.read_text(),re.M):
        if ref.startswith('package:smart_horizons_academy/'):
            target=ROOT/'lib'/ref.split('/',1)[1]
        elif ref.startswith('.'):
            target=file.parent/ref
        else:
            continue
        if not target.resolve().is_file():missing.append((str(file.relative_to(ROOT)),ref))
checks['relative Dart imports resolve']=not missing
for name,value in checks.items():print(('PASS' if value else 'FAIL'),name)
if missing:print('Missing imports:',missing[:20])
print('SOURCE CHECKS:',sum(checks.values()),'/',len(checks),'— NOT COMPILED')
sys.exit(0 if all(checks.values()) else 1)
