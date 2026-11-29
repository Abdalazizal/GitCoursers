#!/usr/bin/env python3
"""Static-only structural audit; does not compile Flutter/Dart."""
from pathlib import Path
import json,re,sys,xml.etree.ElementTree as ET
root=Path(__file__).resolve().parents[1]
errors=[]
def check(ok,label):
 print(('PASS' if ok else 'FAIL')+' | '+label)
 if not ok: errors.append(label)
check('version: 3.57.0+57' in (root/'pubspec.yaml').read_text(), 'version 3.57')
seed=json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
check(len(seed)==15 and sum(len(s['children']) for s in seed)==134,'15 main / 134 child sections preserved')
check([c['id'] for c in seed[0]['children']]==[f'section_01_item_{i:02}' for i in range(1,9)],'first section child IDs preserved')
files=list((root/'lib').rglob('*.dart'))+list((root/'test').rglob('*.dart'))
missing=[]
for f in files:
 for target in re.findall(r"(?m)^import '((?:\.\./|\./)[^']+)';",f.read_text()):
  if not (f.parent/target).resolve().is_file(): missing.append(f'{f.relative_to(root)}: {target}')
check(not missing,f'{len(files)} Dart files: relative imports resolve')
for m in missing: print('  ',m)
for name in ['home_plan_coordinator','home_event_log','home_recovery','home_focus','home_layout','home_motivation','home_theme_backup']:
 check((root/f'lib/core/home/{name}.dart').is_file(),name+' domain engine')
for name in ['home_recovery','home_action_event','home_focus_checkpoint','home_layout','home_motivation','home_named_layouts','home_named_theme','published_book_reader']:
 check((root/f'test/{name}_v357_test.dart').is_file(),name+' test file')
for name in ['home_module_screen','home_alerts_screen','home_focus_screen']:
 check('HomePlanCoordinator.commit' in (root/f'lib/features/home/{name}.dart').read_text(),name+' coordinated update')
for relative in ['lib/features/workspace/study_workspace.dart','lib/features/workspace/cloud_sync_screen.dart','lib/core/home/home_doctor.dart']:
 check('HomeEventLog' in (root/relative).read_text(),relative+' event log validation')
for relative in ['lib/features/workspace/study_workspace.dart','lib/features/workspace/cloud_sync_screen.dart']:
 check('writeRecordsBatch' in (root/relative).read_text(),relative+' batch restore path')
check('savedThemes' in (root/'lib/app/appearance.dart').read_text(),'named global theme support')
check('savedLayouts' in (root/'lib/features/home/home_layout_editor_screen.dart').read_text(),'named dashboard layout support')
check('BookReaderScreen' in (root/'lib/features/home/home_resume_screen.dart').read_text(),'linked published-book reading')
check((root/'lib/core/content/published_book_content.dart').is_file(), 'backward-compatible book chapters')
check('HomePlanCoordinator.commit' in (root/'lib/features/home/home_module_screen.dart').read_text(), 'home planning coordinated writes')
try: ET.parse(root/'android/app/src/main/AndroidManifest.xml'); check(True,'AndroidManifest.xml XML')
except (OSError,ET.ParseError): check(False,'AndroidManifest.xml XML')
for relative in ['tools/verify_project_windows.ps1','tools/verify_project_unix.sh','.github/workflows/flutter_android.yml']:
 check((root/relative).is_file(),relative+' available')
print('\nSTATIC AUDIT:', 'PASS' if not errors else f'FAIL {len(errors)}')
print('Not a Dart analyzer, Flutter test, Gradle build, or device validation.')
sys.exit(bool(errors))
