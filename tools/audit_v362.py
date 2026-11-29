#!/usr/bin/env python3
"""Static source/asset sanity checks only; never a Dart compiler substitute."""
from pathlib import Path
import csv
import json
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
IMPORTANT = {
    'lib/core/academy/academy_curriculum.dart': ['validateNodes', 'validateLinks', 'changeState', 'readBundle'],
    'lib/features/academy/curriculum_studio_screen.dart': ['_commit', '_edit', '_import', '_export'],
    'lib/core/labs/science_models.dart': ['motion', 'linear', 'validateExperiments'],
    'lib/features/labs/science_lab_screen.dart': ['CustomPaint', '_save', '_restore'],
    'test/academy_curriculum_test.dart': ['test(', 'expect('],
    'test/science_models_test.dart': ['test(', 'expect('],
}
issues = []
manifest = (ROOT / 'pubspec.yaml').read_text()
version = re.search(r'^version:\s*([^\n]+)', manifest, re.MULTILINE)
if not version or version.group(1) != '3.62.0+62':
    issues.append('version does not match V3.62')
for path, terms in IMPORTANT.items():
    file = ROOT / path
    if not file.exists():
        issues.append(f'missing {path}')
        continue
    source = file.read_text()
    for term in terms:
        if term not in source: issues.append(f'missing code seam {term} in {path}')

seed = json.loads((ROOT / 'assets/data/sections_seed.json').read_text())
sections = seed['sections']
ids = [child['id'] for s in sections for child in s['children']]
if len(sections) != 15 or len(ids) != 134 or len(set(ids)) != 134:
    issues.append('expected unique 15/134 catalog not found')
if not all(f'section_02_item_{i:02d}' in ids for i in range(1, 12)):
    issues.append('academy branch changed or missing')
if 'section_05_item_04' not in ids:
    issues.append('science branch missing')
with (ROOT / 'docs/TRACEABILITY_AR.csv').open(encoding='utf-8-sig', newline='') as f:
    rows = list(csv.DictReader(f))
if len(rows) != 134 or {r['Requirement ID'] for r in rows} != set(ids):
    issues.append('traceability count or IDs do not match seed')

local_imports = 0
for dart in (ROOT / 'lib').rglob('*.dart'):
    source = dart.read_text()
    for path in re.findall(r"(?:import|export|part)\s+['\"](\.{1,2}/[^'\"]+)['\"]", source):
        local_imports += 1
        if not (dart.parent / path).resolve().is_file():
            issues.append(f'broken local import {dart.relative_to(ROOT)} -> {path}')
for asset in (ROOT / 'assets/data').glob('*.json'):
    try: json.loads(asset.read_text())
    except Exception as e: issues.append(f'invalid asset: {asset}: {e}')

routes = (ROOT / 'lib/features/home/home_screen.dart').read_text()
for term in ['CurriculumStudioScreen', 'ScienceLabScreen', "section_02", "section_05_item_04"]:
    if term not in routes: issues.append(f'missing UI route {term}')
keys = (ROOT / 'lib/features/workspace/study_workspace.dart').read_text()
for term in ['AcademyCurriculum.nodesKey', 'AcademyCurriculum.linksKey', 'ScienceModels.key']:
    if term not in keys: issues.append(f'backup key not integrated: {term}')

result = {
    'type': 'STATIC_INSPECTION_NOT_RUNTIME_TEST',
    'version': version.group(1) if version else 'unknown',
    'catalog_main': len(sections),
    'catalog_children': len(ids),
    'traceability_rows': len(rows),
    'local_imports_checked': local_imports,
    'new_dart_modules_present': len([x for x in IMPORTANT if x.startswith('lib/')]),
    'flutter_analyze': 'NOT_EXECUTED_FLUTTER_SDK_MISSING',
    'flutter_test': 'NOT_EXECUTED_FLUTTER_SDK_MISSING',
    'flutter_build_web': 'NOT_EXECUTED_FLUTTER_SDK_MISSING',
    'flutter_build_apk': 'NOT_EXECUTED_FLUTTER_SDK_MISSING',
    'issues': issues,
    'status': 'PASS_STATIC' if not issues else 'FAIL_STATIC',
}
(ROOT / 'docs/STATIC_CHECK_V362.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(result, ensure_ascii=False, indent=2))
sys.exit(0 if not issues else 1)
