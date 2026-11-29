#!/usr/bin/env python3
"""V5.72 SOURCE CONTRACT checks; deliberately NOT a Dart/Flutter compiler."""
from __future__ import annotations
from datetime import datetime, timezone
from pathlib import Path
import hashlib
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCES = {
    'hub': 'lib/core/home/home_hub.dart',
    'editor': 'lib/features/home/home_layout_editor_screen.dart',
    'model': 'lib/core/home/home_dynamic_cards.dart',
    'versions': 'lib/core/home/studio_design_versions.dart',
    'suites': 'lib/core/home/studio_template_collections.dart',
    'transfer': 'lib/core/home/studio_component_transfer.dart',
    'compact': 'lib/core/home/studio_canvas_organizer.dart',
    'canvas': 'lib/core/home/studio_free_canvas.dart',
    'requirements': 'lib/core/home/studio_requirement_audit.dart',
    'tests': 'test/v572_enterprise_studio_test.dart',
    'widget': 'lib/features/home/widgets/studio_requirements_panel.dart',
    'pubspec': 'pubspec.yaml',
}
results: list[dict] = []

def check(label: str, value: bool):
    results.append({'name': label, 'passed': bool(value)})
    print(('PASS' if value else 'FAIL') + ': ' + label)

files = {key: ROOT / value for key, value in SOURCES.items()}
text = {key: p.read_text(encoding='utf-8') if p.exists() else ''
        for key,p in files.items()}
for key,p in files.items():
    check('file exists '+key, p.is_file())
for key,p in files.items():
    if p.suffix != '.dart': continue
    for imported in re.findall(r"^import\s+['\"]([^'\"]+)['\"]", text[key], re.M):
        if imported.startswith('dart:') or imported.startswith('package:'): continue
        check(f'relative import {key}: {imported}', (p.parent / imported).is_file())
check('new pubspec version', 'version: 5.72.0+172' in text['pubspec'])
check('no-breaking local settings key', "settingsKey = 'home_hub_settings_v1'" in text['hub'])
check('schema version preserved', "'layoutSchemaVersion': 2" in text['hub'])
check('new snapshots persisted on home settings', "'studioVersions': StudioDesignVersions.normalize(input['studioVersions'])" in text['hub'])
check('snapshots are allowlisted design only', 'designKeys' in text['versions'] and "'dailyGoalSeconds'" not in text['versions'])
check('snapshots have count and size limits', all(s in text['versions'] for s in ['maxVersions = 5', 'maxAllBytes', 'maxOneBytes']))
check('restore explicit and design scoped', all(s in text['versions'] for s in ['static Map<String, dynamic> restore', '...current, ...extract']))
check('snapshot deep copy', 'jsonDecode(jsonEncode' in text['versions'])
check('no silent snapshot eviction', "throw const FormatException('وصلت إلى خمس نسخ" in text['versions'])
check('snapshot media budget respected', 'StudioCardMedia.withinBudget' in text['versions'])
check('snapshot UI capture/restore/delete wired', all(s in text['editor'] for s in ['_createStudioVersion', '_restoreStudioVersion', '_deleteStudioVersion']))
check('snapshot restore requires confirmation', 'استعادة التصميم' in text['editor'] and 'changedSections' in text['editor'])
check('preview comparison without private content', 'currentCards' in text['versions'] and 'changedSections' in text['versions'] and "'issues':" not in text['versions'])
check('card suite has six collections', len(re.findall(r"^    '[a-z_]+': \{'title':", text['suites'], re.M)) == 6)
check('suite insert is atomic', 'current.length + specs.length > HomeDynamicCards.maxCards' in text['suites'])
check('suite insert respects existing items', 'final next = [...current];' in text['suites'])
check('suite IDs unique', 'HomeDynamicCards.nextId(next)' in text['suites'])
check('suite group disambiguation', "existing.contains('$group ($index)')" in text['suites'])
check('six suites in UI', '_installStudioCollection' in text['editor'] and 'StudioTemplateCollections.collections.entries' in text['editor'])
check('component transfers use normalization', 'HomeDynamicCards.components' in text['transfer'])
check('component transfer verifies locked status', "cards[index]['locked'] == true" in text['transfer'])
check('component transfer validates image budget', 'StudioCardMedia.withinBudget(cards)' in text['transfer'])
check('component transfer enforces 24 components', 'existing.length + parts.length > 24' in text['transfer'])
check('component transfers UI are wired', all(s in text['editor'] for s in ["value: 'copy_parts'", "value: 'paste_parts'", '_pasteStudioComponents']))
check('device compact prioritizes locked positions', 'for (final card in cards.where((e) => e[\'locked\'] == true))' in text['compact'])
check('device compact collision checks', '_overlaps(position, target)' in text['compact'])
check('device compact atomic save through same boundary', "'studioCanvasLayouts': next" in text['editor'])
check('compact UI requires confirmation', 'تنظيم المساحة' in text['editor'] and '_compactStudioCanvas' in text['editor'])
check('backup keys shared with snapshots', '_designBackupKeys = StudioDesignVersions.designKeys' in text['editor'])
check('backup user settings untouched', "'dailyGoalSeconds'" not in text['versions'])
check('old card image budget still checked before save', "StudioCardMedia.withinBudget(next['dynamicCards'])" in text['editor'])
check('optimistic concurrency still used', 'expectedRaw: _expectedRaw' in text['editor'])
check('undo history still used', 'undoHistory.add' in text['editor'])
check('new requirements evidence tracked', all(f"id: 'ST-{n}'" in text['requirements'] for n in range(22,27)))
check('requirements version updated', "'workingVersion': 'V5.72'" in text['requirements'])
check('no production approval claimed', "'productionApproved': false" in text['requirements'])
check('all new test cases documented', text['tests'].count("test('") >= 10)
check('old test suite retained', (ROOT/'test/v571_studio_enterprise_batch_test.dart').exists())
check('existing dashboard retains canvas', 'StudioFreeCanvasBoard(' in (ROOT/'lib/features/home/home_module_screen.dart').read_text())
# Fast approximate balance check for NEW Dart libraries, ignoring quoted literals
# and comments. It is not a Dart parser or compile proof.
def strip_literals(src: str):
    out=[]; i=0; n=len(src)
    while i<n:
        if src.startswith('//',i):
            stop=src.find('\n',i); i=n if stop<0 else stop; continue
        if src.startswith('/*',i):
            stop=src.find('*/',i+2); i=n if stop<0 else stop+2; continue
        raw = src[i]=='r' and i+1<n and src[i+1] in "\"'"
        if src[i] in "\"'" or raw:
            if raw: i+=1
            quote=src[i]; triple=src.startswith(quote*3,i)
            width=3 if triple else 1; i+=width
            while i<n:
                if src[i]=='\\' and not raw:
                    i+=2; continue
                if src.startswith(quote*width, i):
                    i+=width;break
                i+=1
            out.append(' ');continue
        out.append(src[i]);i+=1
    return ''.join(out)
for label in ('versions','suites','transfer','compact','tests'):
    source=strip_literals(text[label]); stack=[]; okay=True
    pairs={')':'(',']':'[','}':'{'}
    for ch in source:
        if ch in '([{': stack.append(ch)
        elif ch in ')]}':
            if not stack or stack.pop()!=pairs[ch]: okay=False;break
    check('approximate balanced delimiters '+label, okay and not stack)

report = {
    'product': 'Smart Horizons Comprehensive Academy',
    'sourceVersion':'V5.71', 'workingVersion': 'V5.72',
    'dateUtc': datetime.now(timezone.utc).isoformat(),
    'kind': 'static-source-contract-checks-not-a-compiler',
    'checksPassed': sum(c['passed'] for c in results),
    'checksFailed': sum(not c['passed'] for c in results),
    'flutterAnalyzeExecuted': False,
    'flutterTestsExecuted': False,
    'androidBuildExecuted': False,
    'webBuildExecuted': False,
    'productionApproved': False,
    'evidence': results,
    'sha256': {key: hashlib.sha256(path.read_bytes()).hexdigest()
        for key,path in files.items() if path.is_file()},
}
logs=ROOT/'verification_logs'; logs.mkdir(exist_ok=True)
(logs/'V5_72_STATIC_SOURCE_AUDIT.json').write_text(
    json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
print('TOTAL:', report['checksPassed'], 'pass;', report['checksFailed'], 'fail')
sys.exit(0 if report['checksFailed']==0 else 1)
