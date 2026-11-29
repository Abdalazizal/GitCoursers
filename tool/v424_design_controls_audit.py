"""Pure-source inventory. Does not equate local styling to functional parity."""
from pathlib import Path
import csv, re
root=Path(__file__).resolve().parents[1]
pattern=re.compile(r'\b(DropdownButtonFormField|DropdownButton|PopupMenuButton|DropdownMenu|MenuAnchor|AcademySelectField)\s*<')
rows=[]
for path in sorted((root/'lib').rglob('*.dart')):
    for number,line in enumerate(path.read_text(encoding='utf-8').splitlines(),1):
        for match in pattern.finditer(line):
            rows.append((str(path.relative_to(root)),number,match.group(1),
                         'shared' if match.group(1)=='AcademySelectField' else 'inherits_theme'))
out=root/'docs/engineering/V424_PROJECT_CONTROLS_INVENTORY.csv'
out.parent.mkdir(parents=True,exist_ok=True)
with out.open('w',encoding='utf-8-sig',newline='') as f:
    writer=csv.writer(f);writer.writerow(('file','line','widget','design_status'));writer.writerows(rows)
print(f'Inventoried {len(rows)} usages, including {sum(x[2]=="AcademySelectField" for x in rows)} shared selections')
