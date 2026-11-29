#!/usr/bin/env python3
"""V5.73 source contract audit. DOES NOT compile Dart or run Flutter."""
from pathlib import Path
import json
import re
import shutil
from datetime import datetime, timezone
from pygments.lexers import DartLexer
from pygments.token import Token

root=Path(__file__).resolve().parent.parent
checks=[]
def check(label, assertion):
    checks.append({'name':label,'passed':bool(assertion)})

def src(rel):return (root/rel).read_text(encoding='utf-8')

newfiles=[
 'lib/core/home/studio_component_layout.dart',
 'lib/core/home/studio_design_transfer.dart',
 'lib/core/home/studio_bulk_policy.dart',
 'lib/features/home/widgets/studio_component_layout_view.dart',
 'test/v573_enterprise_studio_test.dart',
]
for rel in newfiles:
    check(f'new file {rel}',(root/rel).is_file())
    stack=[]
    mismatched=False
    pairs={')':'(',']':'[','}':'{'}
    for token,value in DartLexer().get_tokens(src(rel)):
        if token in Token.Literal.String or token in Token.Comment:continue
        for char in value:
            if char in '{([':stack.append(char)
            elif char in '})]':
                if not stack or stack[-1]!=pairs[char]:mismatched=True
                else:stack.pop()
    check(f'lexer-balanced Dart new file {rel}',not mismatched and not stack)

models=src('lib/core/home/home_dynamic_cards.dart')
card=src('lib/core/home/studio_component_layout.dart')
view=src('lib/features/home/widgets/studio_component_layout_view.dart')
editor=src('lib/features/home/home_layout_editor_screen.dart')
render=src('lib/features/home/home_module_screen.dart')
transfer=src('lib/core/home/studio_design_transfer.dart')
bulk=src('lib/core/home/studio_bulk_policy.dart')
req=src('lib/core/home/studio_requirement_audit.dart')
verify=src('test/v573_enterprise_studio_test.dart')
for name, text, words in [
 ('component model',models,['componentLayout','gridSpan','visible','StudioComponentLayout.normalizeMode']),
 ('component grid',card,['rows(', 'columns(', 'normalizeSpan(', 'component[\'visible\'] == false']),
 ('responsive rendering widget',view,['LayoutBuilder','Expanded(', 'builder(components','StudioComponentLayout.rows']),
 ('card renderer',render,['StudioComponentLayoutView(', "entry['componentLayout']"]),
 ('editor',editor,['StudioComponentLayout.normalizeMode','_applyStudioBulkPolicy', 'StudioDesignTransfer.decode', 'StudioDesignTransfer.apply', "'componentLayout': componentLayout"]),
 ('package validation',transfer,['fnv1a32:', 'maxExportBytes', 'StudioDesignVersions.designKeys','_validateCanvas','_validateCards','mode == \'replace\'','mode != \'append\'']),
 ('batch policy',bulk,['lockedSkipped','locked','group', 'studyFocus', 'reduceEffects','readability','uniformSpacing']),
 ('QA suite',verify,['testWidgets(', 'throwsFormatException','StudioDesignTransfer', 'V5.73']),
]:
    for word in words:check(f'{name}: {word}',word in text)

for rel in ['lib/core/home/studio_design_transfer.dart','lib/core/home/studio_bulk_policy.dart',
            'lib/core/home/studio_component_layout.dart']:
    check(f'no remote transport {rel}',not re.search(r'\b(?:http|dio|socket|fetch)\s*\(',src(rel),re.I))
ids=re.findall(r"id: '(ST-\d+)'",req)
statecounts={state:len(re.findall(r'state:\s*StudioRequirementState\.'+state+r'\s*,',req))
    for state in ['codePresent','inProgress','blocked','needsDecision']}
check('requirement IDs unique and count 30',len(ids)==30 and len(set(ids))==30)
check('requirement states count to 30',sum(statecounts.values())==30)
check('all approval marked false',"'approved': false" in req and "'productionApproved': false" in req)
check('correct version in requirements',"'workingVersion': 'V5.73'" in req)
check('version in pubspec', 'version: 5.73.0+173' in src('pubspec.yaml'))
check('legacy tests updated',"expect(ids.length, 30)" in src('test/v572_enterprise_studio_test.dart'))
check('test cases written >= 12',len(re.findall(r'\btest(?:Widgets)?\(',verify))>=12)
check('import uses guarded apply', 'StudioDesignTransfer.apply(prefs, incoming, mode: mode)' in editor)
check('bundled Windows QA instructions',(root/'tools/VERIFY_STUDIO_V573_WINDOWS.ps1').exists())
check('bundled Unix QA instructions',(root/'tools/verify_studio_v573.sh').exists())
output={
 'audit':'V5.73 static source contracts only','generatedAtUtc':datetime.now(timezone.utc).isoformat(),
 'checksPassed':sum(c['passed'] for c in checks),'checksFailed':sum(not c['passed'] for c in checks),
 'requirements':statecounts,'flutterSdkAvailable':shutil.which('flutter') is not None,
 'dartSdkAvailable':shutil.which('dart') is not None,
 'flutterAnalyzeExecuted':False,'flutterTestsExecuted':False,
 'androidBuildExecuted':False,'webBuildExecuted':False,'productionApproved':False,
 'checks':checks,
}
(root/'verification_logs').mkdir(exist_ok=True)
(root/'verification_logs/V5_73_STATIC_SOURCE_AUDIT.json').write_text(
    json.dumps(output,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({k:output[k] for k in ['checksPassed','checksFailed','requirements','flutterSdkAvailable','dartSdkAvailable']},ensure_ascii=False,indent=2))
for c in checks:
    if not c['passed']:print('FAILED',c['name'])
if output['checksFailed']:raise SystemExit(2)
