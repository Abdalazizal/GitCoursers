#!/usr/bin/env python3
"""Non-compilation static audit for V5.70. Does not run Dart/Flutter tests."""
from __future__ import annotations
import hashlib
import json
import re
from datetime import datetime, timezone
from pathlib import Path

root = Path(__file__).resolve().parents[1]
checks = {
    'home_dynamic_cards.dart': ('lib/core/home/home_dynamic_cards.dart', [
        'orderedCards(', 'reorderForDevice(', 'setGroupFavorite(',
        'setGroupVisibility(', 'duplicate(', 'validDateWindow(',
        "'orderPhone'", "'orderTablet'", "'orderDesktop'", "'locked'",
    ]),
    'home_layout_editor_screen.dart': ('lib/features/home/home_layout_editor_screen.dart', [
        'StudioRequirementsPanel(', '_reorderDynamicForDevice(',
        '_renameDynamicGroup(', '_groupOperation(', 'ReorderableListView.builder(',
        'StudioRevisionLog.append(', 'HomeLayoutService(widget.store).save(',
    ]),
    'home_module_screen.dart': ('lib/features/home/home_module_screen.dart', [
        'HomeDynamicCards.orderedCards(dynamicCards, device)',
        'HomeDynamicCards.adaptiveUnits(',
    ]),
    'home_hub.dart': ('lib/core/home/home_hub.dart', [
        "'studioRevisions': StudioRevisionLog.normalize(input['studioRevisions'])",
    ]),
    'studio_requirement_audit.dart': ('lib/core/home/studio_requirement_audit.dart', [
        'studio-requirements', 'productionApproved', 'flutterTestsPassed',
        'approved',
    ]),
    'studio_revision_log.dart': ('lib/core/home/studio_revision_log.dart', [
        'maxEntries = 40', 'normalize(', 'append(',
    ]),
    'studio_requirements_panel.dart': (
        'lib/features/home/widgets/studio_requirements_panel.dart', [
            'StudioRequirementAudit.snapshot(', 'Clipboard.setData(',
        ]),
    'v570_test.dart': ('test/v570_studio_device_order_requirements_test.dart', [
        'locked card stays in original slot', 'invalid date windows',
        'HomeHub normalization preserves ranks', 'revision trail is bounded',
    ]),
}
results: dict[str, dict[str, object]] = {}
failures: list[str] = []
for name, (relative, markers) in checks.items():
    path = root / relative
    if not path.is_file():
        failures.append(f'missing:{relative}')
        continue
    code = path.read_text(encoding='utf-8')
    missing = [marker for marker in markers if marker not in code]
    if missing:
        failures.extend(f'marker:{relative}:{marker}' for marker in missing)
    results[name] = {
        'path': relative,
        'bytes': path.stat().st_size,
        'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
        'markers_passed': len(markers) - len(missing),
        'markers_total': len(markers),
    }
    for match in re.finditer(r"import\s+['\"](\.{1,2}/[^'\"]+)['\"]\s*;", code):
        target = (path.parent / match.group(1)).resolve()
        if not target.is_file():
            failures.append(f'missing-import:{relative}:{match.group(1)}')

requirements = (root / checks['studio_requirement_audit.dart'][0]).read_text('utf-8')
ids = re.findall(r"StudioRequirement\(id: '(ST-[0-9]+)'", requirements)
if len(ids) < 12 or len(ids) != len(set(ids)):
    failures.append('requirements_ids_invalid')
if "'productionApproved': false" not in requirements or "'flutterTestsPassed': false" not in requirements:
    failures.append('false_release_approval')
if not re.search(r'^version:\s*5\.70\.0\+170\s*$',
                 (root / 'pubspec.yaml').read_text('utf-8'), re.MULTILINE):
    failures.append('pubspec_version_not_updated')

report = {
    'version': 'V5.70',
    'sourceBase': 'V5.69',
    'checkedAtUtc': datetime.now(timezone.utc).isoformat(),
    'staticSourceMarkersPassed': not failures,
    'dartAnalyzerRun': False,
    'flutterTestsRun': False,
    'androidBuildRun': False,
    'webBuildRun': False,
    'productionApproved': False,
    'requirementsInAudit': len(ids),
    'files': results,
    'failures': failures,
    'warning': 'Structural markers and import paths only. Does not compile Dart or verify UI behavior.',
}
log = root / 'verification_logs' / 'v570_studio_static_audit.json'
log.write_text(json.dumps(report, ensure_ascii=False, indent=2), 'utf-8')
print(json.dumps({'passed': not failures, 'requirements': len(ids),
    'filesChecked': len(results), 'failures': failures}, ensure_ascii=False))
raise SystemExit(0 if not failures else 1)
