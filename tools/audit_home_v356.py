#!/usr/bin/env python3
"""Offline structural audit V3.56; deliberately does not compile Dart/Android."""
from pathlib import Path
import json
import re
import sys
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
errors = []

def check(condition, label):
    print(('PASS' if condition else 'FAIL') + ' | ' + label)
    if not condition:
        errors.append(label)

p = root / 'pubspec.yaml'
check(p.is_file() and 'version: 3.56.0+56' in p.read_text(), 'Version is 3.56.0+56')
raw = json.loads((root / 'assets/data/sections_seed.json').read_text(encoding='utf-8'))
sections = raw['sections']
check(len(sections) == 15 and sum(len(s['children']) for s in sections) == 134,
      'Original 15 main and 134 nested sections retained')
check([c['id'] for c in sections[0]['children']] ==
      [f'section_01_item_{i:02}' for i in range(1, 9)], 'Home module identifiers stable')

for name in ['home_goals', 'home_resume', 'home_journey', 'home_undo',
             'home_doctor', 'home_decisions']:
    check((root / f'lib/core/home/{name}.dart').is_file(), f'{name}: domain engine')
for name in ['home_goals_screen', 'home_resume_screen', 'home_journey_screen',
             'home_doctor_screen']:
    check((root / f'lib/features/home/{name}.dart').is_file(), f'{name}: Flutter UI')
for name in ['home_goals', 'home_resume', 'home_journey', 'home_undo',
             'home_doctor', 'home_decisions']:
    check((root / f'test/{name}_v356_test.dart').is_file(), f'{name}: test present')

all_dart = list((root / 'lib').rglob('*.dart')) + list((root / 'test').rglob('*.dart'))
missing = []
for file in all_dart:
    for target in re.findall(r"(?m)^import '((?:\.\./|\./)[^']+)';", file.read_text(encoding='utf-8')):
        if not (file.parent / target).resolve().is_file():
            missing.append(f'{file.relative_to(root)} -> {target}')
check(not missing, f'Local imports resolved ({len(all_dart)} Dart files)')
for issue in missing: print('  Missing:', issue)

for path in ['lib/features/workspace/study_workspace.dart',
             'lib/features/workspace/cloud_sync_screen.dart']:
    content = (root / path).read_text(encoding='utf-8')
    for symbol in ['HomeGoals.key', 'HomeResume.key', 'HomeJourney.key']:
        check(symbol in content, f'{path}: {symbol} integrated')

home = (root / 'lib/features/home/home_module_screen.dart').read_text(encoding='utf-8')
for word in ['HomeGoalsScreen', 'HomeResumeScreen', 'HomeJourneyScreen',
             'HomeDoctorScreen', 'HomeUndo.restoreTask', 'revision.addListener']:
    check(word in home, f'Home route/wiring: {word}')

try:
    ET.parse(root / 'android/app/src/main/AndroidManifest.xml')
    check(True, 'Android manifest XML parse')
except (OSError, ET.ParseError):
    check(False, 'Android manifest XML parse')
for path in ['android/app/build.gradle', 'android/settings.gradle',
             'android/gradle/wrapper/gradle-wrapper.properties',
             '.github/workflows/flutter_android.yml']:
    check((root / path).is_file(), f'{path} present')

print('\nSTATIC AUDIT:', 'PASS' if not errors else f'FAIL ({len(errors)} errors)')
print('NOTE: does not execute Flutter analyzer/tests, Gradle or APK deployment.')
sys.exit(1 if errors else 0)
