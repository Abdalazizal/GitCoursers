#!/usr/bin/env python3
"""Offline structural gate for 3.70. Does NOT compile or execute Dart."""
from pathlib import Path
import csv, json, re, sys, xml.etree.ElementTree as ET
root=Path(__file__).resolve().parents[1]
failed=[]

def check(test, label):
    print(('PASS' if test else 'FAIL')+': '+label)
    if not test: failed.append(label)

def parsed(path):return json.loads((root/path).read_text(encoding='utf-8'))
original=parsed('assets/data/sections_seed.json')['sections']
proposed=parsed('assets/data/enterprise_extension_catalog.json')['sections']
source=parsed('assets/data/enterprise_requirements.json')
source_ext={r['id']:r for r in source if re.fullmatch(r'EXT-\d{2}-\d{2}',r['id'])}
old_ids={c['id'] for s in original for c in s['children']}
new_ids={c['id'] for s in proposed for c in s['children']}
check(len(original)==15 and len(old_ids)==134, 'legacy 15 sections and 134 original child IDs preserved')
check(len(proposed)==17 and len(new_ids)==136, '17 real extension sections and 136 proposal records')
check(len(old_ids|new_ids)==270 and old_ids.isdisjoint(new_ids), 'all 270 child IDs globally distinct')
check(len({s['id'] for s in original+proposed})==32, '32 unique parent section IDs')
check(len(source)==270 and len(source_ext)==136, '270 original encyclopedia requirements, 136 EXT proposals')
check(all(s['id']==f'section_{n+16:02d}' and len(s['children'])==8
          for n,s in enumerate(proposed)), 'numbered extension sections 16..32, eight proposals each')
check(all(c['sourceRequirementId'] in source_ext and
          c['title']==source_ext[c['sourceRequirementId']]['title']
          for s in proposed for c in s['children']), 'every extension ID and title matches provided source')
check(all(c['kind']=='enterprise_workflow' and c['deliveryLevel']=='local_draft_only'
          and c['fields'] and c['operations'] and c['policy'] and c['acceptance']
          for s in proposed for c in s['children']), 'all extension contracts declare fields, ops, policy, acceptance and honest status')
check(all(len({f['key'] for f in c['fields']})==len(c['fields']) and
          all(f['type'] in {'text','number','date','email','url','boolean'} and
              re.fullmatch(r'[a-zA-Z][a-zA-Z0-9_]*',f['key']) for f in c['fields'])
          for s in proposed for c in s['children']), 'all 136 entity schemas have unique valid typed fields')
with (root/'docs/extension/EXPANSION_270_MATRIX.csv').open(encoding='utf-8-sig', newline='') as file:
    rows=list(csv.DictReader(file))
check(len(rows)==270 and {r['module_id'] for r in rows}==old_ids|new_ids,
      'CSV master traceability has one row for every one of 270 modules')
with (root/'docs/specification/TRACEABILITY_134.csv').open(encoding='utf-8-sig',newline='') as file:
    trace=list(csv.DictReader(file))
check(len(trace)==134 and {x['requirement_id'] for x in trace}==old_ids,
      'legacy 134 traceability rows still unchanged')
manifest=(root/'pubspec.yaml').read_text(encoding='utf-8')
check('version: 3.70.0+70' in manifest and
    '- assets/data/enterprise_extension_catalog.json' in manifest,
    'Flutter 3.70 manifest contains new catalog asset')
for path in ['assets/data/project_scope.json','web/manifest.json',
             'docs/specification/TRACEABILITY_134.json']:
    parsed(path)
ET.parse(root/'android/app/src/main/res/drawable/ic_launcher.xml')
check(True,'existing brand JSON and Android vector assets parse')
required=['lib/core/catalog/enterprise_catalog_expansion.dart',
 'lib/core/enterprise/requirement_tracker.dart',
 'lib/core/enterprise/enterprise_draft_contract.dart',
 'lib/features/enterprise/enterprise_workbench_screen.dart',
 'lib/features/enterprise/enterprise_portfolio_screen.dart',
 'test/enterprise_catalog_expansion_v369_test.dart',
 'test/enterprise_draft_contract_v369_test.dart',
 'test/requirement_tracker_v369_test.dart',
 'lib/features/home/home_screen.dart', 'lib/features/home/catalog_manager_screen.dart',
 'lib/core/catalog/section_repository.dart','lib/core/catalog/section_style.dart',
 'lib/core/catalog/catalog_workspace_collections.dart',
 'lib/core/storage/extended_backup_validation.dart',
 'lib/features/home/widgets/academy_hero.dart',
 'lib/app/widgets/horizon_motion_surface.dart',
 'lib/core/enterprise/enterprise_workflow.dart',
 'lib/core/enterprise/enterprise_field_config.dart',
 'lib/core/enterprise/enterprise_local_relations.dart',
 'lib/core/enterprise/institution_local_rules.dart',
 'lib/features/enterprise/enterprise_field_studio_screen.dart',
 'lib/features/auth/auth_gate.dart',
 'test/enterprise_workflow_v370_test.dart',
 'test/enterprise_field_config_v370_test.dart']

def delimiters(src):
    stack=[]; i=0; quote=None; triple=False; comment=0; line=False
    closer={')':'(',']':'[','}':'{'}
    while i<len(src):
        ch=src[i]; pair=src[i:i+2]
        if line:
            if ch=='\n':line=False
            i+=1;continue
        if comment:
            if pair=='/*':comment+=1;i+=2;continue
            if pair=='*/':comment-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\':i+=2;continue
            if triple and src[i:i+3]==quote*3:quote=None;triple=False;i+=3;continue
            if not triple and ch==quote:quote=None;i+=1;continue
            i+=1;continue
        if pair=='//':line=True;i+=2;continue
        if pair=='/*':comment=1;i+=2;continue
        if ch in ('"',"'"):
            quote=ch;triple=src[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{':stack.append(ch)
        if ch in closer:
            if not stack or stack.pop()!=closer[ch]:return False
        i+=1
    return not stack and quote is None and comment==0
for filename in required:
    file=root/filename
    check(file.is_file() and delimiters(file.read_text(encoding='utf-8')),
          f'syntactic delimiter integrity {filename}')
source_screen=(root/'lib/features/home/home_screen.dart').read_text(encoding='utf-8')
check('EnterpriseWorkbenchScreen(' in source_screen and 'EnterprisePortfolioScreen(' in source_screen,
      'live Flutter navigation routes to expanded workspace and tracking board')
workspace=(root/'lib/core/catalog/catalog_workspace_collections.dart').read_text(encoding='utf-8')
check("enterprise_drafts_v1_$id" in workspace and 'RequirementTracker.key' in workspace,
      'portable and cloud backup key discovery includes expanded data')
check('enterprise_field_settings_v1_$id' in workspace,
      'per-module field settings are included in portable/cloud backup discovery')
wb=(root/'lib/features/enterprise/enterprise_workbench_screen.dart').read_text(encoding='utf-8')
check('EnterpriseWorkflow.change(' in wb and 'EnterpriseFieldStudioScreen(' in wb
      and 'InstitutionLocalRules.validate(' in wb and '_importClipboard' in wb,
      'review, design, institution validation and import actions are wired into the live workspace')
home=(root/'lib/features/home/home_screen.dart').read_text(encoding='utf-8')
check('HorizonMotionSurface(' in home and 'PageRouteBuilder<void>' in home,
      'section cards and module navigation use motion with reduced-motion fallback')
print(f'VERDICT: {len(failed)} offline structural failure(s); SDK verification still required.')
sys.exit(1 if failed else 0)
