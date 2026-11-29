#!/usr/bin/env python3
"""Evidence-only source contract audit. NOT a Dart analyzer or Flutter test runner."""
from pathlib import Path
from datetime import datetime, timezone
import re, json, hashlib, sys
ROOT = Path(__file__).resolve().parents[1]
files = {
    'model': 'lib/core/home/home_dynamic_cards.dart',
    'canvas': 'lib/core/home/studio_free_canvas.dart',
    'canvas_ui': 'lib/features/home/widgets/studio_free_canvas_board.dart',
    'media': 'lib/core/home/studio_card_media.dart',
    'appearance': 'lib/core/home/studio_appearance_engine.dart',
    'diagnostics': 'lib/core/home/studio_design_diagnostics.dart',
    'editor': 'lib/features/home/home_layout_editor_screen.dart',
    'dashboard': 'lib/features/home/home_module_screen.dart',
    'hub': 'lib/core/home/home_hub.dart',
    'requirements': 'lib/core/home/studio_requirement_audit.dart',
    'revisions': 'lib/core/home/studio_revision_log.dart',
    'tests': 'test/v571_studio_enterprise_batch_test.dart',
}
checks = []
def check(name, ok):
    checks.append({'name': name, 'passed': bool(ok)})
    print(('PASS' if ok else 'FAIL') + ': ' + name)

texts = {}
for label, path in files.items():
    target = ROOT / path
    check('source present: '+label, target.is_file())
    if target.exists(): texts[label] = target.read_text(encoding='utf-8')

# Strict relative import target existence (not a compiler/linker).
for label, path in files.items():
    if label not in texts: continue
    target = ROOT / path
    for imported in re.findall(r"^import\s+['\"]([^'\"]+)['\"]", texts[label], re.M):
        if imported.startswith('package:') or imported.startswith('dart:'): continue
        check('relative import: '+label+' -> '+imported,
              (target.parent / imported).resolve().is_file())
check('version V5.71', 'version: 5.71.0+171' in (ROOT/'pubspec.yaml').read_text())
check('legacy preference key unchanged', "settingsKey = 'home_hub_settings_v1'" in texts.get('hub',''))
check('no new schema breaking migration', "'layoutSchemaVersion': 2" in texts.get('hub',''))
check('new canvas normalized at persistence', "'studioCanvasLayouts': StudioFreeCanvas.normalize" in texts.get('hub',''))
check('canvas is backed up', "'studioCanvasLayouts', 'savedLayouts'" in texts.get('editor',''))
check('canvas actually rendered on student home', 'rows.add(StudioFreeCanvasBoard(' in texts.get('dashboard',''))
check('canvas interactive studio preview', 'onMove:' in texts.get('editor','') and 'onResize:' in texts.get('editor',''))
check('canvas collision prevention', 'occupied.values.any' in texts.get('canvas','') and '_overlaps(candidate' in texts.get('canvas',''))
check('canvas locked-card safety', "card.single['locked'] == true" in texts.get('canvas',''))
check('image upload and preview', 'FilePicker.platform.pickFiles' in texts.get('editor','') and 'Image.memory' in texts.get('dashboard',''))
check('image budget before save', "StudioCardMedia.withinBudget(next['dynamicCards'])" in texts.get('editor',''))
check('image budget before import', "StudioCardMedia.withinBudget(incoming['dynamicCards'])" in texts.get('editor',''))
check('only PNG/JPEG with magic bytes', "'image/jpeg'" in texts.get('media','') and "'image/png'" in texts.get('media','') and "_dimensions(" in texts.get('media',''))
check('live metrics on real local data', "case 'average_score'" in texts.get('model','') and 'completedTasks: plan.where' in texts.get('dashboard',''))
check('appearance contrast helper', 'math.pow(value, 2.4)' in texts.get('appearance',''))
check('design audit live UI', 'StudioDesignDiagnostics.inspect' in texts.get('editor','') and 'StudioDesignDiagnostics.summary' in texts.get('editor',''))
check('design audit guarded local contrast repair', '_repairStudioContrast' in texts.get('editor','') and "card['locked'] == true" in texts.get('diagnostics',''))
check('group styling respects locked cards', "card['locked'] == true" in texts.get('appearance',''))
check('undo/redo via _save', '_save({...prefs' in texts.get('editor','') and "undoHistory.add" in texts.get('editor',''))
check('studio changes have metadata-only revision trail', "'canvas'" in texts.get('revisions',''))
check('new test suite has multiple test cases', texts.get('tests','').count("test('") >= 8)
check('audit disclaims runtime acceptance', "'productionApproved': false" in texts.get('requirements','')
  and "'workingVersion': 'V5.71'" in texts.get('requirements',''))
for prefix in ('ST-15','ST-16','ST-17','ST-18','ST-19','ST-20','ST-21'):
    check('new audit item '+prefix, prefix in texts.get('requirements',''))

report = {
 'product': 'Smart Horizons Comprehensive Academy',
 'sourceBaseline': 'V5.70', 'workingVersion': 'V5.71',
 'generatedAt': datetime.now(timezone.utc).isoformat(),
 'auditKind': 'static-source-contracts-only',
 'counts': {'pass': sum(x['passed'] for x in checks), 'fail': sum(not x['passed'] for x in checks)},
 'flutterAnalyzeExecuted': False, 'flutterTestsExecuted': False,
 'androidBuildExecuted': False, 'webBuildExecuted': False,
 'productionApproved': False,
 'checks': checks,
 'hashes': {label: hashlib.sha256((ROOT/path).read_bytes()).hexdigest()
      for label,path in files.items() if (ROOT/path).exists()},
}
logs=ROOT/'verification_logs';logs.mkdir(exist_ok=True)
(logs/'v571_static_contract_audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(f"\nSource contract checks: {report['counts']}")
sys.exit(0 if report['counts']['fail']==0 else 1)
