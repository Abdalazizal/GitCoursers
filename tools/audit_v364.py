#!/usr/bin/env python3
"""Structural v3.64 audit; not a Dart analyzer or Flutter runtime test."""
from pathlib import Path
import csv, json, re, sys
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
issues = []

def check(condition, label):
    if not condition: issues.append(label)

with (root/'assets/data/sections_seed.json').open(encoding='utf-8') as f:
    sections = json.load(f)['sections']
ids = [c['id'] for s in sections for c in s['children']]
check(len(sections)==15 and len(ids)==134 and len(set(ids))==134, '15/134 ids changed')
with (root/'docs/TRACEABILITY_AR.csv').open(encoding='utf-8-sig', newline='') as f:
    matrix=list(csv.DictReader(f))
check(len(matrix)==134 and {r['Requirement ID'] for r in matrix}==set(ids), 'traceability matrix mismatch')
check('version: 3.64.0+64' in (root/'pubspec.yaml').read_text(), 'pubspec version mismatch')

expected = {
 'lib/core/library/library_catalog.dart': ['validateAll(', 'createItem(', 'setProgress(', 'createAnnotation(', 'decodeJson('],
 'lib/features/library/library_studio_screen.dart': ['_save(', '_editItem(', '_read(', '_annotationEditor(', '_import('],
 'lib/core/projects/project_tracker.dart': ['validateAll(', 'unmetDependencies(', 'changeTaskStatus(', 'toCsv('],
 'lib/features/projects/project_tracker_screen.dart': ['_editProject(', '_editTask(', '_changeStatus(', '_projectStatus('],
 'test/library_catalog_test.dart': ['WorkspaceBackupCodec.decode(', 'LibraryCatalog.validateAll('],
 'test/project_tracker_test.dart': ['ProjectTracker.validateAll(', 'WorkspaceBackupCodec.decode('],
 'lib/features/home/home_screen.dart': ['LibraryStudioScreen', 'ProjectTrackerScreen'],
 'lib/features/home/catalog_insights_screen.dart': ['LibraryCatalog.search(', 'ProjectTracker.searchProjects('],
 'lib/features/workspace/study_workspace.dart': ['LibraryCatalog.itemsKey', 'ProjectTracker.projectsKey'],
 'lib/core/storage/backup_codec.dart': ['LibraryCatalog.validateAll(', 'ProjectTracker.validateAll('],
 'lib/core/storage/extended_backup_validation.dart': ['LibraryCatalog.validateItems(', 'ProjectTracker.validateProjects('],
 'docs/diagrams/12_library_domain.mmd': ['LibraryCatalog', 'LocalStore'],
 'docs/diagrams/13_project_domain.mmd': ['ProjectTracker', 'LocalStore'],
 'docs/diagrams/16_library_erd.svg': ['<svg'],
 'docs/diagrams/17_projects_erd.svg': ['<svg'],
}
for name, terms in expected.items():
    path=root/name
    check(path.is_file(), f'missing {name}')
    if path.is_file():
        text=path.read_text(encoding='utf-8')
        for term in terms: check(term in text, f'{name} missing {term}')

home=(root/'lib/features/home/home_screen.dart').read_text()
for widget in ('LibraryStudioScreen', 'ProjectTrackerScreen'):
    check(home.count(f'? {widget}(')==2, f'home routes missing twice: {widget}')
    check(f"import '../{'library/library_studio_screen' if widget.startswith('Library') else 'projects/project_tracker_screen'}.dart';" in home,
          f'import absent {widget}')

workspace=(root/'lib/features/workspace/study_workspace.dart').read_text()
validator=(root/'lib/core/storage/extended_backup_validation.dart').read_text()
codec=(root/'lib/core/storage/backup_codec.dart').read_text()
search=(root/'lib/features/home/catalog_insights_screen.dart').read_text()
for key in ('LibraryCatalog.itemsKey','LibraryCatalog.annotationsKey',
            'ProjectTracker.projectsKey','ProjectTracker.tasksKey'):
    check(workspace.count(key)>=3, f'backup or cloud missing key {key}')
    check(key in validator, f'validator missing key {key}')
    check(key in codec, f'cross-validation missing key {key}')
for token in ('LibraryCatalog.search', 'ProjectTracker.searchProjects',
              'ProjectTracker.validateAll', 'LibraryStudioScreen', 'ProjectTrackerScreen'):
    check(token in search, f'search UI missing {token}')

imports = 0
for dart in (root/'lib').rglob('*.dart'):
    contents = dart.read_text(encoding='utf-8')
    for path in re.findall(r"(?:import|export|part)\s+['\"](\.{1,2}/[^'\"]+)['\"]", contents):
        imports += 1
        check((dart.parent/path).resolve().is_file(), f'broken import {dart.relative_to(root)}: {path}')

for path in (root/'assets').rglob('*.json'):
    try: json.loads(path.read_text(encoding='utf-8'))
    except Exception as ex: issues.append(f'JSON invalid {path}: {ex}')
try: ET.parse(root/'android/app/src/main/AndroidManifest.xml')
except Exception as ex: issues.append(f'Android manifest invalid: {ex}')
for path in [root/'docs/diagrams/16_library_erd.svg',root/'docs/diagrams/17_projects_erd.svg']:
    try: ET.parse(path)
    except Exception as ex: issues.append(f'SVG invalid {path}: {ex}')

# This is a delimiter and literal check, not Dart syntax/type checking.
def delimiter_problem(source):
    i=0; n=len(source); stack=[]; frames=[['code',None,False,False]]
    matching={')':'(',']':'[','}':'{'}
    while i<n:
        frame=frames[-1]; mode=frame[0]; ch=source[i]
        if mode=='string':
            quote,triple,raw=frame[1],frame[2],frame[3]
            length=3 if triple else 1
            if source.startswith(quote*length,i):
                frames.pop();i+=length;continue
            if ch=='\\' and not raw:
                i+=2;continue
            if ch=='$' and not raw and i+1<n and source[i+1]=='{':
                stack.append(('{',i,'interpolation'))
                frames.append(['code',None,False,False]);i+=2;continue
            i+=1;continue
        if source.startswith('//',i):
            j=source.find('\n',i+2);i=n if j<0 else j+1;continue
        if source.startswith('/*',i):
            depth=1;i+=2
            while i<n and depth:
                if source.startswith('/*',i):depth+=1;i+=2
                elif source.startswith('*/',i):depth-=1;i+=2
                else:i+=1
            if depth: return 'unterminated block comment'
            continue
        raw=ch in 'rR' and i+1<n and source[i+1] in "\"'" and (i==0 or not (source[i-1].isalnum() or source[i-1]=='_'))
        q=i+1 if raw else i
        if q<n and source[q] in "\"'":
            quote=source[q];triple=source.startswith(quote*3,q)
            frames.append(['string',quote,triple,raw]);i=q+(3 if triple else 1);continue
        if ch in '([{':stack.append((ch,i,'normal'))
        elif ch in ')]}':
            if not stack or stack[-1][0]!=matching[ch]:return f'unexpected {ch} at {i}'
            open_char,loc,kind=stack.pop()
            if kind=='interpolation': frames.pop()
        i+=1
    if len(frames)!=1:return 'unfinished string or interpolation'
    if stack:return f'unclosed delimiter {stack[-1]}'
    return None

checked=[]
for name in expected:
    if name.endswith('.dart'):
        err=delimiter_problem((root/name).read_text(encoding='utf-8'))
        if err:issues.append(f'delimiter checker {name}: {err}')
        checked.append(name)
result={
 'inspection':'STATIC_STRUCTURE_ONLY_NOT_DART_COMPILER',
 'version':'3.64.0+64', 'main_sections':len(sections),'subsections':len(ids),
 'trace_rows':len(matrix),'library_routes':9,'special_project_routes':3,
 'relative_imports_checked':imports, 'new_test_files':2,
 'new_dart_files_delimiter_checked':len(checked),
 'flutter_analyze':'NOT_RUN_NO_SDK','flutter_test':'NOT_RUN_NO_SDK',
 'flutter_build_web':'NOT_RUN_NO_SDK','android_build':'NOT_RUN_NO_SDK',
 'status':'PASS_STATIC' if not issues else 'FAIL_STATIC','issues':issues,
}
(root/'docs/STATIC_CHECK_V364.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(result,ensure_ascii=False,indent=2))
sys.exit(bool(issues))
