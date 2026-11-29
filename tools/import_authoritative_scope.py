from pathlib import Path
import json,re,hashlib
root=Path(__file__).resolve().parents[1]
src=root/'docs/specification/AUTHORITATIVE_SPEC_AR.txt'
s=src.read_text(encoding='utf-8-sig'); lines=s.splitlines()
phase_map={1:1,2:3,3:3,4:4,5:6,6:7,7:4,8:8,9:8,10:9,11:7,12:9,13:6,14:2,15:2}
units={};phases=[];heads=[i for i,x in enumerate(lines) if x.startswith('#')]+[len(lines)]
for a,b in zip(heads,heads[1:]):
 h=lines[a];body='\n'.join(lines[a+1:b]).strip();m=re.search(r'section_\d+_item_\d+',h)
 if m:
  rid=m.group()
  if rid not in units: units[rid]={'id':rid,'title':h.split('—')[-1].strip(),'description':body,'origin':'متطلب أصلي','phase':phase_map[int(rid.split('_')[1])],'sourceLine':a+1}
  else: units[rid]['description']+='\n\n'+h+'\n'+body
 m=re.match(r'### المرحلة (\d+) — (.+)',h)
 if m:
  acceptance=next(x.split('**شروط الخروج:**',1)[1].strip() for x in lines[a+1:b] if x.startswith('**شروط الخروج:**'))
  phases.append({'id':int(m.group(1)),'title':m.group(2),'description':body,'acceptance':acceptance})
assert len(units)==134 and len(phases)==10
payload={'schemaVersion':1,'source':'Smart_Horizons_Complete_Ultimate_Enterprise_Encyclopedia_AR_2026-11-14.txt','sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'phases':phases,'requirements':list(units.values())}
(root/'assets/data/project_scope.json').write_text(json.dumps(payload,ensure_ascii=False,indent=2))
print('Imported 134 unique units and 10 phases; all source paragraphs retained in authoritative document.')
