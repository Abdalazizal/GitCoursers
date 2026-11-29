#!/usr/bin/env python3
"""Offline structural audit. Does NOT compile Dart or build Android."""
from pathlib import Path
import json
import re
import sys
import xml.etree.ElementTree as ET
root=Path(__file__).resolve().parents[1]
errors=[]
def check(ok,description):
    print(('PASS' if ok else 'FAIL')+' '+description)
    if not ok: errors.append(description)

sections=json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
check(len(sections)==15 and sum(len(s['children']) for s in sections)==134,
      '15 main sections and 134 subsections retained')
check([c['id'] for c in sections[0]['children']]==[f'section_01_item_{i:02}' for i in range(1,9)],
      'eight stable home module IDs')
check('version: 3.55.0+55' in (root/'pubspec.yaml').read_text(),'app version 3.55')
for name in ('home_focus','home_intelligence','home_layout','home_alerts','home_theme_backup'):
    check((root/f'lib/core/home/{name}.dart').is_file(),f'{name} engine exists')
for name in ('home_focus_screen','home_coach_screen','home_layout_editor_screen','home_alerts_screen'):
    check((root/f'lib/features/home/{name}.dart').is_file(),f'{name} screen exists')
for name in ('home_intelligence','home_focus','home_alerts','home_layout_v355','home_theme_backup','home_plan_calendar_sync'):
    check((root/f'test/{name}_test.dart').is_file(),f'{name} test exists')
for f in (root/'lib').rglob('*.dart'):
    for target in re.findall(r"(?m)^import '((?:\.\./|\./)[^']+)';",f.read_text(encoding='utf8')):
        if not (f.parent/target).resolve().is_file(): errors.append(f'broken import {f.relative_to(root)}->{target}')
check(not errors,'all local Dart imports resolve')
try:
    ET.parse(root/'android/app/src/main/AndroidManifest.xml'); check(True,'AndroidManifest parses')
except ET.ParseError: check(False,'AndroidManifest parses')
for f in ['android/app/build.gradle','android/settings.gradle','android/gradle/wrapper/gradle-wrapper.properties',
          '.github/workflows/flutter_android.yml']:
    check((root/f).is_file(),f'{f} exists')
print('STATIC AUDIT RESULT:', 'PASS' if not errors else f'FAIL ({len(errors)} issues)')
if errors:
    for e in errors: print('ERROR',e)
    sys.exit(1)
