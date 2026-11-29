#!/usr/bin/env python3
"""V3.71 SOURCE STRUCTURE GATE, not Dart analyze, Flutter test, or build."""
from pathlib import Path
import json,re,sys,subprocess
from ast import literal_eval
root=Path(__file__).resolve().parents[1]
checks=[]
def check(name,condition):
    checks.append((name,bool(condition)))
    print(('PASS' if condition else 'FAIL')+': '+name)
sections=json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
extensions=json.loads((root/'assets/data/enterprise_extension_catalog.json').read_text())['sections']
legacy={c['id'] for s in sections for c in s['children']}
expanded={c['id'] for s in extensions for c in s['children']}
check('15 original sections, 134 IDs',len(sections)==15 and len(legacy)==134)
check('17 extended sections, 136 IDs',len(extensions)==17 and len(expanded)==136)
check('32 parents and 270 distinct submodules',len(sections+extensions)==32 and
      len(legacy|expanded)==270 and legacy.isdisjoint(expanded))
manifest=(root/'pubspec.yaml').read_text()
check('Flutter source version is V3.71', 'version: 3.71.0+71' in manifest)
source=(root/'lib/features/home/home_screen.dart').read_text()
interactive={'section_19_item_04','section_21_item_02', 'section_21_item_03',
  'section_21_item_04','section_21_item_05','section_21_item_06','section_21_item_08'}
check('seven operational navigation routes mapped',
      all("'"+id+"'" in source for id in interactive) and
      'SpacedReviewScreen(' in source and 'ScienceLabScreen(' in source)
files=[
 'lib/core/learning/review_policy.dart',
 'lib/core/learning/spaced_review.dart',
 'lib/core/labs/science_models.dart',
 'lib/core/enterprise/enterprise_domain_rules.dart',
 'lib/core/enterprise/enterprise_clipboard_import.dart',
 'lib/core/enterprise/enterprise_csv.dart',
 'lib/features/labs/science_lab_screen.dart',
 'lib/features/workspace/spaced_review_screen.dart',
 'test/review_policy_v371_test.dart',
 'test/science_suite_v371_test.dart',
 'test/enterprise_integrity_v371_test.dart',
]
check('new source and test files exist',all((root/path).is_file() for path in files))
collections=(root/'lib/core/catalog/catalog_workspace_collections.dart').read_text()
backup=(root/'lib/core/storage/extended_backup_validation.dart').read_text()
check('review policy reachable by backup/restore and validated',
      'ReviewPolicy.key' in collections and 'ReviewPolicy.validate' in backup)
check('scientific engine has runnable domain APIs',
      all(method in (root/'lib/core/labs/science_models.dart').read_text() for method in
        ['sampledPoints(', 'measurementsCsv(', 'compareResults(']))
check('review writes use compare-and-set',
      "expectedRaw: {SpacedReview.key: _stateRaw}" in (root/'lib/features/workspace/spaced_review_screen.dart').read_text())
check('enterprise clipboard import resets local approval',
      "'status': 'draft'" in (root/'lib/core/enterprise/enterprise_clipboard_import.dart').read_text())
check('enterprise CSV formula mitigation is connected',
      'EnterpriseCsv.encode(' in (root/'lib/features/enterprise/enterprise_workbench_screen.dart').read_text())

# Lightweight scanner ignores strings, template content, and Dart comments.
def delimiters(src):
    stack=[]; quote=None; triple=False; i=0; block=0; line=False
    openers='([{'; closer={')':'(',']':'[','}':'{'}
    while i <len(src):
      ch=src[i]; pair=src[i:i+2]
      if line:
        if ch=='\n':line=False
        i+=1;continue
      if block:
        if pair=='/*':block+=1;i+=2;continue
        if pair=='*/':block-=1;i+=2;continue
        i+=1;continue
      if quote:
        if ch=='\\':i+=2;continue
        if triple and src[i:i+3]==quote*3:quote=None;triple=False;i+=3;continue
        if not triple and ch==quote:quote=None;i+=1;continue
        i+=1;continue
      if pair=='//':line=True;i+=2;continue
      if pair=='/*':block=1;i+=2;continue
      if ch in ("'",'"'):
        quote=ch;triple=src[i:i+3]==ch*3;i+=3 if triple else 1;continue
      if ch in openers:stack.append(ch)
      if ch in closer:
        if not stack or stack.pop()!=closer[ch]:return False
      i+=1
    return not stack and quote is None and block==0
for name in files:
    check('balanced Dart delimiters: '+name,delimiters((root/name).read_text()))
print(f'CHECKS: {sum(ok for _,ok in checks)} passed / {len(checks)} total; Flutter SDK tests not run.')
sys.exit(0 if all(ok for _,ok in checks) else 1)
