#!/usr/bin/env python3
"""Static UI control inventory. No invented Flutter-test pass assertions."""
from pathlib import Path
import re, json, csv
root = Path(__file__).resolve().parents[1]
forms = [
    ('legacy_dropdown', r'\bDropdownButton\s*<'),
    ('form_dropdown', r'\bDropdownButtonFormField\s*<'),
    ('modern_dropdown', r'\bDropdownMenu\s*<'),
    ('popup_menu', r'\bPopupMenuButton\s*<'),
    ('menu_anchor', r'\bMenuAnchor\s*\('),
    ('premium_action', r'\bAcademyPremiumMenu\.action\s*<'),
    ('shared_select', r'\bAcademySelectField\s*<'),
]
rows=[]
for path in (root/'lib').rglob('*.dart'):
    text = path.read_text(encoding='utf-8')
    for name, patt in forms:
        for match in re.finditer(patt,text):
            rows.append({'file':path.relative_to(root).as_posix(),
                         'line':text.count('\n',0,match.start())+1,
                         'component':name,
                         'global_theme_applies':name not in {'premium_action', 'shared_select'},
                         'manual_review':'feature-specific layout or embedded hardcoded colors may still need review'})
rows.sort(key=lambda r:(r['component'],r['file'],r['line']))
out=root/'docs/engineering/V423_UI_CONTROLS_INVENTORY.csv'
out.parent.mkdir(parents=True,exist_ok=True)
with out.open('w',encoding='utf-8',newline='') as f:
    writer=csv.DictWriter(f,fieldnames=rows[0] if rows else ['file','line','component','global_theme_applies','manual_review'])
    writer.writeheader(); writer.writerows(rows)
counts={kind:sum(r['component']==kind for r in rows) for kind,_ in forms}
(root/'docs/engineering/V423_UI_CONTROLS_SUMMARY.json').write_text(
    json.dumps({'counts':counts,'total_occurrences':len(rows),
        'scope':'source tokens (not exercised/rendered widgets)',
        'not_verified':'runtime visuals and screens with explicit non-theme colors'},
        ensure_ascii=False,indent=2),encoding='utf-8')
print('UI menu inventory:',counts,'total:',len(rows))
