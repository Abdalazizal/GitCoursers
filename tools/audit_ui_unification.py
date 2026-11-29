#!/usr/bin/env python3
"""Read-only inventory. Counts source declarations, NOT runtime UI coverage."""
from pathlib import Path
import csv, json, re
ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / 'lib'
TAGS = ('PopupMenuButton', 'DropdownButton(', 'DropdownButtonFormField(',
        'AcademySelectField<', 'AcademyPremiumMenu.action<',
        'AcademySectionHeader(', 'AcademyActionToolbar(',
        'AcademyTableViewport(', 'AcademyCard(', 'HorizonListRow(')
rows = []
for p in sorted(LIB.rglob('*.dart')):
    content = p.read_text(encoding='utf-8')
    for token in TAGS:
        for m in re.finditer(re.escape(token), content):
            rows.append({'file':str(p.relative_to(ROOT)),
                         'line': content.count('\n', 0, m.start()) + 1,
                         'component': token})
report = ROOT / 'docs/engineering/V435_UI_COMPONENT_INVENTORY.csv'
report.parent.mkdir(parents=True, exist_ok=True)
with report.open('w', encoding='utf-8-sig', newline='') as f:
    writer = csv.DictWriter(f, fieldnames=('file','line','component'))
    writer.writeheader(); writer.writerows(rows)
counts = {kind:sum(x['component']==kind for x in rows) for kind in TAGS}
summary = {'description':'Static source usage counts; not proof of visual or functional acceptance',
           'dart_files':len(list(LIB.rglob('*.dart'))),
           'counts':counts,
           'runtime_flutter_tests':'not executed by this script'}
(ROOT/'docs/engineering/V435_UI_AUDIT.json').write_text(
    json.dumps(summary, ensure_ascii=False, indent=2)+'\n',encoding='utf-8')
print(json.dumps(summary, ensure_ascii=False, indent=2))
