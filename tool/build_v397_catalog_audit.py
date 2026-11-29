#!/usr/bin/env python3
"""Offline catalog audit. Reports source routing, not untested runtime success."""
from pathlib import Path
import json,csv,re
root=Path(__file__).resolve().parents[1]
seed=json.loads((root/'assets/data/sections_seed.json').read_text(encoding='utf-8'))['sections']
ext=json.loads((root/'assets/data/enterprise_extension_catalog.json').read_text(encoding='utf-8'))['sections']
requirements=json.loads((root/'assets/data/enterprise_requirements.json').read_text(encoding='utf-8'))
req_by_id={r['id']:r for r in requirements}
assert len(req_by_id)==270 and len(seed)==15 and len(ext)==17
rows=[]
for section in seed+ext:
 for child in section['children']:
  module_id=child['id'];r=req_by_id[child.get('sourceRequirementId',module_id)]
  sid=section['id']
  if sid in {'section_02','section_04','section_07','section_08'}:
   route='وحدة متخصصة تتبع رقم التبويب'
  elif sid=='section_01': route='لوحات رئيسية ووظائف مستقلة'
  elif sid=='section_03':route='مشغل/قارئ/مكتبة حسب النظام'
  elif sid=='section_05': route='مختبر/محاكي/مساحة عملية'
  elif sid=='section_06':route='اختبارات متخصصة أو صفحة قسم مشتركة'
  elif sid=='section_09':route='مركز التنبيهات'
  elif sid=='section_13' and module_id in ['section_13_item_01','section_13_item_02','section_13_item_07']:
   route='متتبع المشاريع'
  elif child.get('kind')=='enterprise_workflow': route='مساحة أعمال مؤسسية قابلة للتخصيص'
  else: route='مساحة قسم عامة/لوحة متخصصّة حسب التوجيه'
  desc=child.get('description') or r.get('description') or ''
  rows.append([sid,section['title'],module_id,child['title'],route,
     'نعم' if desc else 'غير محدد',
     'tooltip ديناميكي من الوصف/المصفوفة',
     'بانتظار Flutter analyze + Widget + Chrome/Android'])
assert len(rows)==270 and len(set(x[2] for x in rows))==270
p=root/'docs/engineering/V397_CATALOG_AUDIT_AR.csv'
with p.open('w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f);w.writerow(['القسم ID','القسم','النظام ID','النظام','عائلة مسار الشاشة','توثيق وظيفة','tooltip','الاعتماد التشغيلي'])
 w.writerows(rows)
print('Catalog audit',len(seed)+len(ext),'sections;',len(rows),'distinct modules;',p.name)
