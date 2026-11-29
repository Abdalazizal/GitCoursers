#!/usr/bin/env python3
"""No Flutter SDK is needed. Structural assertions ONLY, never compilation proof."""
from pathlib import Path
import re
import sys
ROOT=Path(__file__).resolve().parent.parent
checks=[]
def check(label,ok):
    checks.append((label,bool(ok)))
    print(('PASS' if ok else 'FAIL')+' — '+label)
def read(path):return (ROOT/path).read_text(encoding='utf-8')
check('Flutter version 4.0.0+100','version: 4.0.0+100' in read('pubspec.yaml'))
check('approved user screenshot preserved',(ROOT/'docs/design/reference_images/v400_approved_main_dashboard.png').is_file())
check('source reference uses a vector mountain hero','HorizonMountainPainter' in read('lib/features/home/widgets/academy_hero.dart'))
check('new hero painter is decorative', (ROOT/'lib/app/widgets/horizon_mountain_art.dart').is_file())
check('reference blue preset exists','المرجع الأزرق الملكي' in read('lib/app/appearance.dart'))
check('nav sidebar variants persist','visual_nav_variant_v400' in read('lib/features/home/catalog_navigation.dart'))
check('back-to-home action has real callback',"_activateSection(HomeHub.sectionId)" in read('lib/features/home/home_screen.dart'))
check('refresh button reloads the catalog','إعادة تحميل الأقسام من التخزين' in read('lib/features/home/home_screen.dart') and 'reload();' in read('lib/features/home/home_screen.dart'))
check('section designer is connected','SectionViewDesigner(' in read('lib/features/home/home_screen.dart'))
check('section views persist via validated record writes','SectionViewPreferences.upsert(' in read('lib/features/home/home_screen.dart'))
check('designer has save/cancel/restore','حفظ التخصيص' in read('lib/features/home/widgets/section_view_designer.dart') and 'استعادة الافتراضي' in read('lib/features/home/widgets/section_view_designer.dart') and 'إلغاء' in read('lib/features/home/widgets/section_view_designer.dart'))
check('section help auto expires','Timer(widget.waitDuration + widget.visibleFor' in read('lib/app/widgets/timed_tooltip.dart'))
check('web route animation disabled for performance','kIsWeb ? Duration.zero' in read('lib/features/home/home_screen.dart'))
check('today timeline uses stored tasks',"HomeTodayTimeline(" in read('lib/features/home/home_screen.dart'))
check('calendar search connected to saved items',"onChanged: (value) => setState(() => query = value)" in read('lib/features/calendar/academic_calendar_screen.dart'))
check('calendar refresh reloads records','setState(_load)' in read('lib/features/calendar/academic_calendar_screen.dart'))
check('calendar mini map preference saved','calendar_show_month_map_v400' in read('lib/features/calendar/academic_calendar_screen.dart'))
check('appointment time adjustments available','بداية +15 د' in read('lib/features/calendar/academic_calendar_screen.dart') and 'ابدأ الآن' in read('lib/features/calendar/academic_calendar_screen.dart'))
check('month and agenda use stored instances','CalendarProMonth(' in read('lib/features/calendar/academic_calendar_screen.dart') and 'CalendarProAgenda(' in read('lib/features/calendar/academic_calendar_screen.dart'))
check('widget regression tests written',(ROOT/'test/v400_premium_navigation_calendar_test.dart').is_file())
broken=[]
for p in list((ROOT/'lib').rglob('*.dart'))+list((ROOT/'test').rglob('*.dart')):
 for ref in re.findall(r"^\s*import\s+['\"]([^'\"]+)['\"]",p.read_text(),flags=re.M):
  if ref.startswith('package:smart_horizons_academy/'):
   target=ROOT/'lib'/ref.split('/',1)[1]
  elif ref.startswith('dart:') or ref.startswith('package:'):continue
  else:target=p.parent/ref
  if not target.resolve().is_file():broken.append(f'{p.relative_to(ROOT)} -> {ref}')
check('all local Dart imports resolve', not broken)
if broken:print('\n'.join(broken[:15]))
print(f'{sum(ok for _,ok in checks)}/{len(checks)} structural checks. NO Flutter analyze, runtime test, or screen matching performed.')
sys.exit(0 if all(ok for _,ok in checks) else 1)
