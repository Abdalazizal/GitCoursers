#!/usr/bin/env python3
"""Source integrity only; no Flutter/Dart compilation, tests or app execution."""
from pathlib import Path
import csv, json, re, sys, zipfile
root = Path(__file__).resolve().parents[1]
checks=[]
def check(name, ok):checks.append((name,bool(ok)))
check('version pinned to 3.73', 'version: 3.73.0+73' in (root/'pubspec.yaml').read_text())
with (root/'docs/engineering/BATCH_PLAN_9x30.csv').open(encoding='utf-8-sig',newline='') as f:plan=list(csv.DictReader(f))
with (root/'docs/engineering/BATCH_01_PROGRESS_V373.csv').open(encoding='utf-8-sig',newline='') as f:first=list(csv.DictReader(f))
with (root/'docs/engineering/BATCH_02_KICKOFF_V373.csv').open(encoding='utf-8-sig',newline='') as f:second=list(csv.DictReader(f))
check('270 systems divided into nine 30-item batches',len(plan)==270 and all(sum(r['batch']==str(i) for r in plan)==30 for i in range(1,10)))
check('unique stable module IDs',len({r['module_id'] for r in plan})==270)
check('batch 1 IDs preserved',len(first)==30 and [r['module_id'] for r in first]==[r['module_id'] for r in plan[:30]])
check('batch 2 IDs preserved',len(second)==30 and [r['module_id'] for r in second]==[r['module_id'] for r in plan[30:60]])
check('no unverified 100 percent claims in recorded state', all(r['fully_accepted']=='NO' for r in first) and all(r['accepted']=='NO' for r in second))
check('only first item of batch 2 marked started',sum('IMPLEMENTATION_STARTED' in r['v373_status'] for r in second)==1 and second[0]['module_id']=='section_04_item_04')
structure=json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
extensions=json.loads((root/'assets/data/enterprise_extension_catalog.json').read_text())['sections']
ids=[c['id'] for s in structure+extensions for c in s['children']]
check('32 sections 270 systems',len(structure)==15 and len(extensions)==17 and len(ids)==270 and len(set(ids))==270)
check('all nine batch ids equal catalog ids',{r['module_id'] for r in plan}==set(ids))
source=(root/'lib/features/academy/curriculum_studio_screen.dart').read_text()
quality=(root/'lib/features/academy/curriculum_quality_screen.dart').read_text()
check('curriculum quality screen linked with edit guard', 'if (widget.canEdit) IconButton(tooltip: \'تقرير جودة المناهج' in source and 'required this.canEdit' in quality)
check('optional week parents wired in editor and validator','AcademyCurriculum.parentOptions[type]' in source and 'parentOptions[type]' in (root/'lib/core/academy/academy_curriculum.dart').read_text())
check('lesson summary writes local with revision guards','LessonSummaryBridge.draft(' in (root/'lib/features/academy/lesson_reading_screen.dart').read_text() and 'AcademyCurriculum.nodesKey: rawNodes' in (root/'lib/features/academy/lesson_reading_screen.dart').read_text())
knowledge=(root/'lib/features/knowledge/knowledge_studio_screen.dart').read_text()
check('custom note templates wired in UI',all(n in knowledge for n in ['_editTemplate(', '_saveTemplates(', 'KnowledgeTemplates.builtIns','_toggleTemplate(']))
check('code snippet extraction wired in UI', 'CodeSnippets.fromDocuments(records' in knowledge and 'snippet.content' in knowledge)
ws=(root/'lib/features/workspace/study_workspace.dart').read_text()
backup=(root/'lib/core/storage/extended_backup_validation.dart').read_text()
check('new templates participate in backup and validation', 'KnowledgeTemplates.key: widget.store.readRecords' in ws and ws.count('KnowledgeTemplates.key') >= 4 and 'KnowledgeTemplates.validate(records)' in backup)
modified=['lib/core/academy/academy_curriculum.dart', 'lib/core/academy/curriculum_quality.dart', 'lib/core/academy/lesson_summary_bridge.dart', 'lib/core/knowledge/knowledge_templates.dart', 'lib/core/knowledge/code_snippets.dart','lib/core/storage/extended_backup_validation.dart','lib/features/academy/curriculum_quality_screen.dart','lib/features/academy/curriculum_studio_screen.dart','lib/features/academy/lesson_reading_screen.dart','lib/features/knowledge/knowledge_studio_screen.dart','lib/features/workspace/study_workspace.dart']
modified += [str(x.relative_to(root)) for x in (root/'test').glob('*v373_test.dart')]
check('all changed target files exist',all((root/x).is_file() for x in modified))
missing=[]
for file in (root/'lib').rglob('*.dart'):
    for rel in re.findall(r'''(?m)^import ['"](\.{1,2}/[^'"]+)['"]''',file.read_text()):
        if not (file.parent/rel).is_file(): missing.append((file,rel))
check('all relative Dart imports resolve',not missing)
if missing:print('MISSING IMPORTS',missing[:5])
# Minimal lexer: detects unbalanced delimiters outside line/block comments and
# single/double/triple strings; this does NOT parse Dart syntax.
def brackets(source):
    stack=[];q=None;triple=False;i=0;block=0;line=False
    pairFor={')':'(',']':'[','}':'{'}
    while i<len(source):
        char=source[i];pair=source[i:i+2]
        if line:
            if char=='\n':line=False
            i+=1;continue
        if block:
            if pair=='/*':block+=1;i+=2;continue
            if pair=='*/':block-=1;i+=2;continue
            i+=1;continue
        if q:
            if char=='\\':i+=2;continue
            if triple and source[i:i+3]==q*3:q=None;triple=False;i+=3;continue
            if not triple and char==q:q=None;i+=1;continue
            i+=1;continue
        if pair=='//':line=True;i+=2;continue
        if pair=='/*':block=1;i+=2;continue
        if char in "'\"":q=char;triple=source[i:i+3]==char*3;i+=3 if triple else 1;continue
        if char in '([{':stack.append(char)
        if char in pairFor and (not stack or stack.pop()!=pairFor[char]):return False
        i+=1
    return not stack and not q and not block
for filename in modified: check('balanced delimiters: '+filename,brackets((root/filename).read_text()))
for name, ok in checks:print(('PASS' if ok else 'FAIL')+' '+name)
print(f'{sum(ok for _,ok in checks)}/{len(checks)} STATIC checks; no Dart compilation or runtime tests.')
sys.exit(not all(x for _,x in checks))
