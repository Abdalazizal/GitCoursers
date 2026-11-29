#!/usr/bin/env python3
"""Phase 01 reproducible structural checks; NOT Flutter analyzer or widget tests."""
import csv
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

root=pathlib.Path(__file__).resolve().parents[1]
problems=[]
results=[]
def check(name, success):
    results.append((name,bool(success)))
    if not success:problems.append(name)

try:
    catalog=json.loads((root/'assets/data/sections_seed.json').read_text(encoding='utf-8'))['sections']
    ids=[c['id'] for main in catalog for c in main['children']]
    check('stable main/child IDs',len(catalog)==15 and len(ids)==134 and len(set(ids))==134)
    check('8 home subsections stable',ids[:8]==[f'section_01_item_{i:02}' for i in range(1,9)])
except Exception as error:
    problems.append(f'catalog unreadable: {error}');ids=[]
with (root/'docs/phases/phase_01_requirements.csv').open(encoding='utf-8-sig',newline='') as file:
    traced=list(csv.DictReader(file))
check('134 trace rows + 6 architecture rows',len(traced)==140)
check('all 134 IDs covered once',set(ids)=={r['requirement_id'] for r in traced if r['parent_id']!='FOUNDATION'})
check('no unverified phase item labeled complete', all(
    'مكتمل' not in r['stage01_status'] and 'PASS_FLUTTER' not in r['evidence_strength']
    for r in traced))

hub=(root/'lib/core/home/home_hub.dart').read_text(encoding='utf-8')
editor=(root/'lib/features/home/home_layout_editor_screen.dart').read_text(encoding='utf-8')
service=(root/'lib/core/home/home_layout_service.dart').read_text(encoding='utf-8')
module=(root/'lib/features/home/home_module_screen.dart').read_text(encoding='utf-8')
main=(root/'lib/features/home/home_screen.dart').read_text(encoding='utf-8')
check('legacy settings key preserved',"settingsKey = 'home_hub_settings_v1'" in hub)
check('schema guard and compare-and-set', 'layoutSchemaVersion' in service and
      'compareAndSet' in service and 'expectedRaw' in service)
check('viewport profiles normalized', 'normalizeProfiles' in hub and
      'forWidth' in (root/'lib/core/home/home_layout.dart').read_text(encoding='utf-8'))
check('real three viewport editor', all(f"'{v}'" in editor for v in ('phone','tablet','desktop')))
check('reorder uses adjusted index', 'HomeLayout.reorderAdjusted(visible, a, b)' in editor)
check('8 home routes', 'section_01_item_0[1-8]' in main)
check('bounded Home web deep links', 'HomeDeepLink.homeChild' in main and (root/'lib/core/home/home_deep_link.dart').exists())
check('metrics disclose lineage', 'HomeMetricEvidence.fromRecords' in module and
      'MetricEvidenceCard(metric:' in module)
check('schedule conflicts do not write', 'HomeScheduleInsights.conflicts' in module and
      'writeRecords' not in (root/'lib/core/home/home_schedule_insights.dart').read_text(encoding='utf-8'))
check('live task revisions', 'widget.store.revision.addListener' in module and
      'widget.store.revision.addListener' in (root/'lib/features/home/learner_dashboard_screen.dart').read_text(encoding='utf-8'))
check('reduced-motion setting applied', 'DesignTokens.animate(context' in main)
check('OS text scaling retained', 'system.textScaler.scale(1)' in (root/'lib/app/app.dart').read_text(encoding='utf-8'))
check('V3.64 source version unchanged until runtime sign-off',
      'version: 3.64.0+64' in (root/'pubspec.yaml').read_text(encoding='utf-8'))

relpaths=['test/home_phase01_layout_test.dart','test/home_phase01_repository_test.dart',
    'test/home_phase01_metrics_test.dart','test/home_phase01_schedule_test.dart',
    'test/home_phase01_metric_widget_test.dart','test/home_phase01_deep_link_test.dart',
    'docs/phases/phase_01_design.md','docs/phases/PHASE_01_IMPLEMENTATION_AR.md',
    'docs/phases/PHASE_01_QA_EVIDENCE_AR.md',
    'docs/phases/PHASE_01_RISKS_AR.md',
    'tools/verify_phase01_windows.ps1']
for relative in relpaths:
    check(f'present: {relative}',(root/relative).is_file())
for svg in (root/'docs/phases/diagrams').glob('*.svg'):
    try:
        doc=ET.parse(svg)
        check(f'svg parses: {svg.name}',doc.getroot().tag.endswith('svg'))
    except Exception:
        check(f'svg parses: {svg.name}',False)

# File references only; not a Dart compiler / analyzer.
for dart in (root/'lib').rglob('*.dart'):
    source=dart.read_text(encoding='utf-8')
    for ref in re.findall(r"^(?:import|export|part)\s+['\"](\.{1,2}/[^'\"]+)['\"]",source,re.M):
        if not (dart.parent/ref).resolve().is_file():
            problems.append(f'broken Dart relative reference: {dart.relative_to(root)}:{ref}')
print(json.dumps({'status':'PASS_STATIC' if not problems else 'FAIL_STATIC',
    'checks_run':len(results),'failures':problems,
    'limits':'No flutter analyze/test/build/web/Android/profile run by this script.'},ensure_ascii=False,indent=2))
sys.exit(1 if problems else 0)
