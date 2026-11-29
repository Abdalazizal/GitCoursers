#!/usr/bin/env python3
"""Source-only consistency checks, NOT Dart compilation or system approval."""
from pathlib import Path
import json,csv,re,sys
root=Path(__file__).resolve().parents[1]
checks=[]
def check(name,condition):
    checks.append((name,condition))

pubspec=(root/'pubspec.yaml').read_text(encoding='utf-8')
check('version is V3.72', 'version: 3.72.0+72' in pubspec)
sections=json.loads((root/'assets/data/sections_seed.json').read_text(encoding='utf-8'))['sections']
extensions=json.loads((root/'assets/data/enterprise_extension_catalog.json').read_text(encoding='utf-8'))['sections']
all_source_ids=[c['id'] for s in sections+extensions for c in s['children']]
check('32 main groups and 270 distinct module IDs', len(sections)==15 and len(extensions)==17 and
      len(all_source_ids)==270 and len(set(all_source_ids))==270)

for filename in ['docs/engineering/BATCH_PLAN_9x30.csv','docs/engineering/BATCH_01_ACCEPTANCE_30.csv',
                 'lib/core/delivery/module_batches.dart','test/delivery_batches_v372_test.dart',
                 'test/knowledge_safe_import_v372_test.dart','test/curriculum_import_preview_v372_test.dart']:
    check('exists '+filename,(root/filename).is_file())
with (root/'docs/engineering/BATCH_PLAN_9x30.csv').open(encoding='utf-8-sig') as f: rows=list(csv.DictReader(f))
with (root/'docs/engineering/BATCH_01_ACCEPTANCE_30.csv').open(encoding='utf-8-sig') as f: first=list(csv.DictReader(f))
check('270 rows',len(rows)==270)
check('9 groups of 30',all(sum(r['batch']==str(i) for r in rows)==30 for i in range(1,10)))
check('all ids unique',len({r['module_id'] for r in rows})==270)
check('first 30 ordered',len(first)==30 and [r['module_id'] for r in rows[:30]]==[r['module_id'] for r in first])
check('nothing automatically certified',all(r['certified']=='NO' for r in rows) and all(r['accepted']=='NO' for r in first))
code=(root/'lib/core/delivery/module_batches.dart').read_text()
parsed=re.findall(r"'section_\d{2}_item_\d{2}'",code)
check('Dart ID list exactly matches matrix',[s.strip("'") for s in parsed]==[r['module_id'] for r in rows])
check('Dart IDs match shipped catalog seeds',set(s.strip("'") for s in parsed)==set(all_source_ids))
portfolio=(root/'lib/features/enterprise/enterprise_portfolio_screen.dart').read_text()
check('batch UI is connected','ModuleBatches.counts(selectedBatch, evidence)' in portfolio and 'ModuleBatches.has(id, selectedBatch)' in portfolio)
check('safe import is connected','KnowledgeStudio.previewImport(records, incoming)' in (root/'lib/features/knowledge/knowledge_studio_screen.dart').read_text())
check('curriculum conflict preview is connected','AcademyCurriculum.previewMerge(current, bundle)' in (root/'lib/features/academy/curriculum_studio_screen.dart').read_text())
router=(root/'lib/features/home/home_screen.dart').read_text()
check('learning room routes linked to specialized screens', all(token in router for token in
      ['section_03_item_01','section_03_item_02','section_03_item_03','section_03_item_04',
       'section_03_item_05','section_03_item_06','section_03_item_07','section_03_item_08',
       'LessonPresentationScreen','MediaStudio','LocalFilesScreen','LearningRoomScreen']))
check('new presentation has learner-controlled navigation and accessible animation',
      'LessonPresentation.move(index, delta, length)' in (root/'lib/features/academy/lesson_presentation_screen.dart').read_text() and
      'MediaQuery.disableAnimationsOf(context)' in (root/'lib/features/academy/lesson_presentation_screen.dart').read_text())
missing_imports=[]
for file in (root/'lib').rglob('*.dart'):
    for rel in re.findall(r"(?m)^import ['\"](\.{1,2}/[^'\"]+)['\"]",file.read_text(encoding='utf-8')):
        if not (file.parent/rel).is_file():missing_imports.append(f'{file.relative_to(root)} -> {rel}')
check('all relative Dart imports reference existing files',not missing_imports)
if missing_imports:print('Unresolved: ',missing_imports[:10])
for name,passed in checks:print(('PASS' if passed else 'FAIL')+' '+name)
print(f'{sum(x for _,x in checks)}/{len(checks)} source-structure checks passed; no Flutter runtime was executed.')
sys.exit(0 if all(x for _,x in checks) else 1)
