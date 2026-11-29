#!/usr/bin/env python3
"""Conservative source-only checks for V3.95; NOT a Dart compiler."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
source = lambda path: (ROOT / path).read_text(encoding='utf-8')
checks = {
    'version 3.95': 'version: 3.95.0+95' in source('pubspec.yaml'),
    'learner route centralized': 'HomeRouteKeys.isLearnerBoard' in source('lib/features/home/home_screen.dart'),
    'learner board opens directly': '? LearnerDashboardScreen(store: widget.store,' in source('lib/features/home/home_screen.dart'),
    'old overview uses direct learner': 'return LearnerDashboardScreen(store: widget.store,' in source('lib/features/home/home_module_screen.dart'),
    'drawer closes first': '_shellKey.currentState?.closeDrawer();' in source('lib/features/home/home_screen.dart'),
    'search waits for modal dismissal': 'await horizonShowBottomSheet<void>' in source('lib/features/home/home_screen.dart'),
    'prevent repeated category reload': 'HomeNavigationPolicy.needsCatalogReload' in source('lib/features/home/home_screen.dart'),
    'native dismissible bottom sheet': 'showModalBottomSheet<T>(' in source('lib/app/widgets/horizon_motion_list.dart'),
    'stagger capped': '_entranceMotionLimit = 4;' in source('lib/app/widgets/horizon_motion_list.dart'),
    'hover localized': 'class _NavigationHoverState extends State<_NavigationHover>' in source('lib/features/home/catalog_navigation.dart'),
    'learner loading state': 'جارٍ تحميل لوحة الطالب من السجلات المحلية' in source('lib/features/home/learner_dashboard_screen.dart'),
    'learner recovery state': 'تعذر تجهيز عرض لوحة الطالب' in source('lib/features/home/learner_dashboard_screen.dart'),
    'navigation route tests': (ROOT / 'test/home_navigation_v395_test.dart').exists(),
    'learner rendering test': (ROOT / 'test/learner_dashboard_initial_render_v395_test.dart').exists(),
}
# All relative local Dart imports, including within tests.
broken=[]
for path in list((ROOT/'lib').rglob('*.dart'))+list((ROOT/'test').rglob('*.dart')):
    for ref in re.findall(r"^\s*import\s+['\"]([^'\"]+)['\"]", path.read_text(encoding='utf-8'), re.M):
        if ref.startswith('package:smart_horizons_academy/'):
            target = ROOT/'lib'/ref.split('/',1)[1]
        elif ref.startswith('package:') or ref.startswith('dart:'):
            continue
        else:
            target = path.parent/ref
        if not target.resolve().is_file():
            broken.append(f'{path.relative_to(ROOT)} -> {ref}')
checks['local Dart imports resolve'] = not broken
for name,passed in checks.items():
    print(('PASS' if passed else 'FAIL')+' '+name)
if broken:
    print('\n'.join(broken[:15]))
print(f'{sum(checks.values())}/{len(checks)} structure checks passed. Runtime: NOT RUN.')
sys.exit(0 if all(checks.values()) else 1)
