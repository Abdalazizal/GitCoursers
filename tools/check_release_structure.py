#!/usr/bin/env python3
"""Non-compiling release sanity checks; NOT a Flutter test replacement."""
from pathlib import Path
import json
import re
import sys
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
issues = []

def check(condition, description):
    if condition:
        print('PASS', description)
    else:
        issues.append(description)
        print('FAIL', description)

catalog = json.loads((root/'assets/data/sections_seed.json').read_text(encoding='utf8'))['sections']
check(len(catalog) == 15, '15 main sections preserved in catalog seed')
check(sum(len(s['children']) for s in catalog) == 134, '134 seeded subsections preserved')
check([c['id'] for c in catalog[0]['children']] ==
    [f'section_01_item_{i:02}' for i in range(1, 9)], '8 stable Home subsection IDs')

home = (root/'lib/features/home/home_screen.dart').read_text(encoding='utf8')
modules = (root/'lib/features/home/home_module_screen.dart').read_text(encoding='utf8')
engine = (root/'lib/core/home/home_hub.dart').read_text(encoding='utf8')
check('HomeModuleScreen(' in home and 'section_01_item_0[1-8]' in home,
      'Home subsection cards open dedicated module router')
check(all(f'{i} => _{name}()' in modules for i,name in enumerate(
    ['overview','metrics','progress','today','urgent','activity','recommendations','shortcuts'],1)),
    '8 Home modules have separate working views')
check('createQuickTask' in engine and 'completeTask' in engine and 'rescheduleTask' in engine,
    'Home includes safe write operations for study tasks')
check('settingsKey' in engine and 'reorder' in modules.lower(), 'Persistent Home settings and shortcut ordering')
check('HomeHub.settingsKey' in (root/'lib/features/workspace/study_workspace.dart').read_text(),
    'Home preferences included in workspace backup')
check('SectionRepository.key' in (root/'lib/features/workspace/study_workspace.dart').read_text(),
    'Catalog metadata included in workspace backup')
check('StudyPlan.key' in (root/'lib/features/workspace/study_workspace.dart').read_text(),
    'Saved study plan included in workspace backup')

pubspec = (root/'pubspec.yaml').read_text(encoding='utf8')
version = re.search(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$', pubspec, re.M)
check(version is not None and version.group(1) == '3' and
      version.group(2) == version.group(4),
      'Flutter release semantic version is consistent with its build number')
for asset in re.findall(r'^    - (assets/.*)$',pubspec,flags=re.M):
    check((root/asset).exists(), f'asset exists: {asset}')
try:
    ET.parse(root/'android/app/src/main/AndroidManifest.xml')
    check(True, 'AndroidManifest.xml parses as XML')
except ET.ParseError:
    check(False, 'AndroidManifest.xml parses as XML')
check((root/'android/app/src/main/kotlin/com/siraj/networkacademy/MainActivity.kt').exists(),
      'Android activity exists')

for relative in [
    'lib/core/home/home_hub.dart','lib/features/home/home_module_screen.dart',
    'lib/features/home/home_screen.dart','lib/features/home/catalog_manager_screen.dart',
    'lib/features/workspace/study_workspace.dart','lib/features/workspace/cloud_sync_screen.dart',
    'test/home_hub_test.dart','test/home_catalog_backup_test.dart',
]:
    file = root/relative
    check(file.is_file(), f'file exists: {relative}')
    if not file.exists(): continue
    # All relative Dart imports must refer to a real file.
    for target in re.findall(r"^import '(\.{1,2}/[^']+)';",file.read_text(encoding='utf8'),re.M):
        check((file.parent/target).resolve().is_file(), f'import resolves: {relative} -> {target}')

print(f'\nResult: {"PASS" if not issues else "FAIL"}; {len(issues)} issue(s)')
if issues:
    sys.exit(1)
