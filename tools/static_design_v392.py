#!/usr/bin/env python3
"""Portable, read-only structural inspection of V3.92 visual changes.
Never interprets these checks as successful Flutter compilation or UI testing.
"""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parent.parent
checks = []
def check(label, ok):
    checks.append((label, bool(ok)))
    print(('PASS' if ok else 'FAIL') + ': ' + label)

def read(rel):
    return (root / rel).read_text(encoding='utf-8')

app = read('lib/app/app.dart')
check('MaterialApp uses one named builder', len(re.findall(r'(?m)^      builder: \(context, child\)', app)) == 1)
check('The single builder preserves RTL, accessible scale and motion',
      all(x in app for x in ['MotionScope(', 'TextDirection.rtl', 'TextScaler.linear(scale)']))
check('V3.92 pubspec version', 'version: 3.92.0+92' in read('pubspec.yaml'))
hero = read('lib/app/widgets/horizon_surfaces.dart')
check('Shared Hero uses brand color and responsive breakpoints',
      all(x in hero for x in ['_HorizonLightWaves', 'DesignTokens.radiusPanel', 'bounds.maxWidth < 520']))
check('Shared panels use theme-dependent gradient',
      'final decoratedBody =' in hero and 'HorizonThemeExtension.of(context)' in hero)
actions = read('lib/app/widgets/reference_design_shell.dart')
check('Branded shortcut tiles use actual callbacks',
      'class ReferenceActionTiles' in actions and 'onTap: action.onTap' in actions)
check('Shortcut tiles change columns with width',
      'width < 690 ? 2' in actions and 'width < 1050 ? 3' in actions)
nav = read('lib/features/home/catalog_navigation.dart')
check('Theme chooser is scroll bounded',
      'BoxConstraints(maxHeight: 225)' in nav and 'SingleChildScrollView(' in nav)
home = read('lib/features/home/home_screen.dart')
check('Home has a real daily plan from stored tasks',
      '_TodayTasksPreview' in home and 'DashboardFocus.dueToday(tasks' in home)
check('Mobile navbar displays brand logo',
      'AcademyBrandMark(size: 33' in home)
check('Responsive mobile and desktop chart layout exists',
      'width >= 630' in read('lib/app/widgets/premium_analytics.dart'))
check('Visual preferences include existing and new design scopes',
      all("'"+s+"'" in read('lib/app/widgets/dashboard_visual_scope.dart')
        for s in ['quiz','knowledge','enterprise','labs','library','learner','learning','assistant']))
notes = read('lib/features/knowledge/knowledge_editor_dialog.dart')
check('Notes editor width constrained to viewport',
      'final editorWidth =' in notes and 'final threeColumns =' in notes)
check('Knowledge charts controlled with same preference as KPI',
      'مخططات الاستوديو' in read('lib/features/knowledge/knowledge_studio_screen.dart'))
check('Library charts can be hidden without deleting sources',
      "scope: 'library'" in read('lib/features/library/library_studio_screen.dart'))
check('Learning and assistant controls available',
      "scope: 'learning'" in read('lib/features/workspace/media_studio.dart')
      and "scope: 'assistant'" in read('lib/features/home/home_coach_screen.dart'))
check('Widget tests written', (root / 'test/design_parity_v392_widget_test.dart').is_file())
check('All ten source reference designs preserved',
      len(list((root/'docs/design/reference_images').glob('*.png'))) >= 10)
# Relative imports only; conditions and package imports are left intact.
missing = []
for path in (root / 'lib').rglob('*.dart'):
    text = path.read_text(encoding='utf-8')
    for destination in re.findall(r"import\s+'(\.{1,2}/[^']+\.dart)'", text):
        if not (path.parent / destination).is_file():
            missing.append(f'{path.relative_to(root)} -> {destination}')
check('All local Dart imports exist', not missing)
for item in missing[:20]:
    print('  missing import: ' + item)
print(f'{sum(ok for _,ok in checks)}/{len(checks)} STRUCTURAL checks; NOT Flutter analyze/test or visual approval')
sys.exit(0 if all(ok for _, ok in checks) else 1)
