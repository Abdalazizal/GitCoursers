#!/usr/bin/env python3
"""Derive the 17 proposal groups from the existing supplied engineering encyclopedia.
Do not generate arbitrary screens or replace the 134 original identifiers.
"""
import json,re,csv
from pathlib import Path
root=Path(__file__).resolve().parents[1]
rows=json.loads((root/'assets/data/enterprise_requirements.json').read_text(encoding='utf-8'))
assert len(rows)==270
ext=[r for r in rows if re.fullmatch(r'EXT-\d\d-\d\d',r['id'])]
assert len(ext)==136
sections={
1:('الإدارة المؤسسية','إدارة المؤسسات والفروع والعزل والصلاحيات عبر بنية موثوقة.','people','0D9488'),
2:('هندسة المناهج والاعتماد','نماذج الخطط والاعتماد الأكاديمي ومواءمة المخرجات.','school','2563EB'),
3:('صناعة المحتوى التفاعلي','إنتاج المحتوى متعدد الوسائط والتحرير والمراجعة.','video','8B5CF6'),
4:('التعلم التكيفي','ملفات التعلم والتشخيص والمسارات الفردية القائمة على الأدلة.','brain','0F766E'),
5:('هندسة الذكاء الاصطناعي','حوكمة الذكاء المساعد وتقييم الجودة وحماية الخصوصية.','robot','0284C7'),
6:('النمذجة والمحاكاة المتقدمة','النماذج والتجارب والقياسات بإرشادات سلامة.','lab','D97706'),
7:('التقويم والتحليل المتقدم','تصميم التقييمات وتحليل النزاهة وجودة الأسئلة.','assessment','EA580C'),
8:('إدارة التدريس والمعلمين','جداول التدريس ومتابعة التكاليف والفصول والتسليمات.','lesson','6366F1'),
9:('الأسرة وحماية المتعلم','الموافقات والأمان والتواصل الأسري المسؤول.','people','0891B2'),
10:('البحث العلمي والمراجعة','إدارة خطط البحث والاستشهادات والتجارب والمراجعة.','science','10B981'),
11:('المهارات والمسار المهني','أدلة الكفاءات والمحافظ المهنية والاعتمادات.','achievements','CA8A04'),
12:('الإتاحة والترجمة','إتاحة التجربة للغات مختلفة واحتياجات متنوعة.','library','7C3AED'),
13:('التكاملات وواجهات البرمجة','واجهات التشغيل والربط المؤسسي وتبادل البيانات.','network','0D9488'),
14:('تحليلات المؤسسة','مقاييس أداء موثقة ولوحات قرار تعتمد على بيانات مأذونة.','analytics','0369A1'),
15:('الاشتراكات والمنح','تخطيط الاشتراكات والمنح والفوترة دون مدفوعات محلية وهمية.','work','B45309'),
16:('الأمن والخصوصية والامتثال','الحماية والتدقيق وطلبات خصوصية البيانات.','security','DC2626'),
17:('هندسة تشغيل المنصة','صحة الأنظمة والإصدارات والإطلاق الآمن والنسخ الاحتياطي.','settings','475569'),
}
def extract(pattern,desc):
 m=re.search(pattern,desc)
 assert m,desc[:80]
 return m.group(1).strip()

def field_type(key):
 if re.search(r'(date|_at$|deadline|timestamp|expires|created|updated)',key):return 'date'
 if re.search(r'(count|capacity|score|hours|credits|budget|cost|price|limit|latency|revision|version|duration|rate|percent)',key):return 'number'
 if key.endswith('_url') or key in ('url','source_url','webhook_url'): return 'url'
 if 'email' in key:return 'email'
 if key in ('active','enabled','approved'):return 'boolean'
 return 'text'

new=[]
for group,(title,desc,icon,color) in sections.items():
 sid=f'section_{group+15:02d}'
 children=[]
 for item in ext:
  match=re.fullmatch(r'EXT-(\d\d)-(\d\d)',item['id'])
  if int(match.group(1))!=group:continue
  no=int(match.group(2))
  purpose=extract(r'لماذا يوجد: ([^\.]+)\.',item['description'])
  contract=extract(r'كيان البيانات/حقول العقد: `([^`]+)`',item['description'])
  operations=extract(r'أزرار العمليات التالية: ([^\.]+)\.',item['description']).split('، ')
  policy=extract(r'سياسة التحكم والخصوصية: ([^\.]+)\.',item['description'])
  acceptance=extract(r'معيار قبول ملاحظ: ([^،]+)',item['description'])
  fields=[]
  for key in contract.split(','):
   key=key.strip()
   assert re.fullmatch(r'[a-zA-Z][a-zA-Z0-9_]*',key),(item['id'],key)
   fields.append({'key':key,'type':field_type(key),'label':key.replace('_',' ').capitalize()})
  children.append({'id':f'{sid}_item_{no:02d}',
    'sourceRequirementId':item['id'],'title':item['title'],
    'description':purpose,'enabled':True,'order':no-1,
    'kind':'enterprise_workflow','deliveryLevel':'local_draft_only',
    'schemaVersion':1,'fields':fields,'operations':operations,
    'acceptance':acceptance,'policy':policy})
 assert len(children)==8, (group,len(children))
 new.append({'id':sid,'title':title,'description':desc,'icon':icon,
   'color':color,'secondaryColor':'0B1120','order':group+14,'enabled':True,
   'layout':'grid','density':'balanced','headerStyle':'gradient',
   'cardStyle':'soft','columns':0,'children':children,
   'origin':'expert_proposal','deliveryLevel':'local_draft_only'})
assert len(new)==17 and len({c['id'] for s in new for c in s['children']})==136
out=root/'assets/data/enterprise_extension_catalog.json'
out.write_text(json.dumps({'schemaVersion':1,'source':'2026-11-14 enterprise requirements EXT-01..EXT-17','sections':new},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
mat=root/'docs/extension/EXPANSION_270_MATRIX.csv'
mat.parent.mkdir(parents=True,exist_ok=True)
seed=json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
with mat.open('w',encoding='utf-8-sig',newline='') as f:
 w=csv.writer(f,lineterminator='\n');w.writerow(['section_id','section_title','module_id','module_title','source_id','type','status','implementation'])
 for s in seed:
  for c in s['children']:
   w.writerow([s['id'],s['title'],c['id'],c['title'],c['id'],'original','existing_unverified','existing_route'])
 for s in new:
  for c in s['children']:
   w.writerow([s['id'],s['title'],c['id'],c['title'],c['sourceRequirementId'],'proposal','local_workbench_only','contract_form_crud'])
print('Generated 17 additional groups and 136 proposal contracts -> 32/270 total')
