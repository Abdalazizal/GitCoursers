#!/usr/bin/env python3
"""V3.63 static inspection ONLY. Does not parse/compile Dart or run Flutter."""
from pathlib import Path
import csv, json, re, subprocess, sys, xml.etree.ElementTree as ET

root=Path(__file__).resolve().parents[1]
problems=[]
def require(ok,label):
    if not ok: problems.append(label)

pubspec=(root/'pubspec.yaml').read_text(encoding='utf-8')
require(re.search(r'^version: 3\.63\.0\+63\s*$',pubspec,re.M) is not None, 'Version must be 3.63.0+63')
with (root/'assets/data/sections_seed.json').open(encoding='utf-8') as f: sections=json.load(f)['sections']
ids=[c['id'] for s in sections for c in s['children']]
require(len(sections)==15 and len(ids)==134 and len(set(ids))==134, 'Stable 15/134 catalog')
with (root/'docs/TRACEABILITY_AR.csv').open(encoding='utf-8-sig',newline='') as f: matrix=list(csv.DictReader(f))
require(len(matrix)==134 and {r['Requirement ID'] for r in matrix}==set(ids), 'All 134 trace rows match seed')

modules={
 'lib/core/knowledge/knowledge_studio.dart': ['create(', 'revise(', 'restore(', 'validate(', 'search(', 'exportDocument('],
 'lib/core/calendar/academic_calendar.dart': ['create(', 'reschedule(', 'validate(', 'occurrences(', 'conflicts(', 'toIcs('],
 'lib/features/knowledge/knowledge_studio_screen.dart': ['_edit(', '_versions(', '_archive(', '_save('],
 'lib/features/calendar/academic_calendar_screen.dart': ['_edit(', '_state(', '_save(', '_pickDateTime('],
 'test/knowledge_studio_test.dart': ['test(', 'WorkspaceBackupCodec'],
 'test/academic_calendar_test.dart': ['test(', 'WorkspaceBackupCodec'],
}
for rel, terms in modules.items():
    p=root/rel
    require(p.is_file(),f'Missing {rel}')
    if p.is_file():
        for term in terms: require(term in p.read_text(encoding='utf-8'), f'Missing {term} in {rel}')

routes=(root/'lib/features/home/home_screen.dart').read_text()
for name in ('KnowledgeStudioScreen','AcademicCalendarScreen'):
    require(routes.count(f'? {name}(')==2, f'Missing double routing {name}')

store=(root/'lib/features/workspace/study_workspace.dart').read_text()
valid=(root/'lib/core/storage/extended_backup_validation.dart').read_text()
for key in ('KnowledgeStudio.key','AcademicCalendar.key'):
    require(store.count(key)>=3, f'Backup/cloud/read inclusion missing for {key}')
    require(key in valid,f'Backup schema not validated: {key}')

search=(root/'lib/features/home/catalog_insights_screen.dart').read_text()
for key in ('KnowledgeStudio.search','AcademicCalendar.validate','AcademicCalendarScreen','KnowledgeStudioScreen'):
    require(key in search,f'Local search does not expose {key}')

imports_checked=0
for dart in (root/'lib').rglob('*.dart'):
    source=dart.read_text(encoding='utf-8')
    for item in re.findall(r"(?:import|export|part)\s+['\"](\.{1,2}/[^'\"]+)['\"]", source):
        imports_checked+=1
        require((dart.parent/item).resolve().is_file(),f'Broken import {dart.relative_to(root)}: {item}')

for path in (root/'assets').rglob('*.json'):
    try: json.loads(path.read_text(encoding='utf-8'))
    except Exception as ex: problems.append(f'JSON asset {path}: {ex}')
try: ET.parse(root/'android/app/src/main/AndroidManifest.xml')
except Exception as ex: problems.append(f'AndroidManifest.xml: {ex}')
for i in range(8,12):
    require(len(list((root/'docs/diagrams').glob(f'{i:02d}_*.mmd')))==1,
      f'Missing source editable diagram {i:02d}')
result={'inspection':'STATIC_ONLY_NOT_DART_PARSER_OR_RUNTIME',
  'version':'3.63.0+63','main_sections':len(sections),
  'subsections':len(ids),'traceability_rows':len(matrix),
  'new_specialist_routes':20,'local_dart_imports_resolved':imports_checked,
  'new_test_files':2,
  'flutter_analyze':'NOT_EXECUTED_SDK_UNAVAILABLE',
  'flutter_test':'NOT_EXECUTED_SDK_UNAVAILABLE',
  'flutter_build_web':'NOT_EXECUTED_SDK_UNAVAILABLE',
  'flutter_build_apk':'NOT_EXECUTED_SDK_UNAVAILABLE',
  'issues':problems,'status':'PASS_STATIC' if not problems else 'FAIL_STATIC'}
(root/'docs/STATIC_CHECK_V363.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
sys.exit(bool(problems))
