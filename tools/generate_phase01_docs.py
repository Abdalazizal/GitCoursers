#!/usr/bin/env python3
"""Regenerate evidence-based phase 01 scope map + traceability from V3.64 sources.

No runtime feature status is inferred from a catalog entry. This script does not
edit product code or user records. Requires only the Python standard library.
"""
import csv
import json
import pathlib
import shutil
import subprocess
from datetime import date

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs' / 'phases'
DIAGRAMS = OUT / 'diagrams'
OUT.mkdir(parents=True, exist_ok=True)
DIAGRAMS.mkdir(parents=True, exist_ok=True)

catalog = json.loads((ROOT/'assets/data/sections_seed.json').read_text(encoding='utf-8'))['sections']
with (ROOT/'docs/Smart_Horizons_134_Modules_Matrix_AR.csv').open(encoding='utf-8-sig',newline='') as f:
    required = list(csv.DictReader(f))
with (ROOT/'docs/TRACEABILITY_AR.csv').open(encoding='utf-8-sig',newline='') as f:
    previous = {r['Requirement ID']:r for r in csv.DictReader(f)}
assert len(catalog) == 15 and sum(len(c['children']) for c in catalog) == 134
assert len(required) == 134
ids = [c['id'] for s in catalog for c in s['children']]
assert len(ids) == len(set(ids)) == 134
assert set(ids) == {r['معرّف الفرعي'] for r in required}

rows=[]
for r in required:
    ident = r['معرّف الفرعي']
    old=previous.get(ident,{})
    phase='01' if r['معرّف الرئيسي']=='section_01' else 'مرحلة لاحقة؛ عقد عام فقط'
    src=old.get('واجهة/مكوّن مرصود','غير موثق')
    data=old.get('البيانات','غير موثق')
    tests=old.get('الاختبار','لا يوجد اختبار قبول محقق')
    status='جزئي — يحتاج Flutter وUI وقبول المستخدم' if phase=='01' else 'خارج نطاق المرحلة 01 — الحالة التاريخية كما في مصفوفة V3.64'
    if ident=='section_01_item_01':
        tests+='; test/home_phase01_layout_test.dart; test/home_phase01_repository_test.dart'
    if ident=='section_01_item_02':
        tests+='; test/home_phase01_metrics_test.dart; test/home_phase01_metric_widget_test.dart'
    if ident=='section_01_item_04':
        tests+='; test/home_phase01_schedule_test.dart'
    rows.append({
        'requirement_id':ident, 'phase':phase,
        'parent_id':r['معرّف الرئيسي'], 'parent_name':r['القسم الرئيسي'],
        'module_name':r['القسم الفرعي'], 'capability':r['النطاق الوظيفي المطلوب'],
        'specific_controls':r['الخصائص والتحكم'],
        'acceptance':r['معيار قبول خاص'],
        'source_files':src,
        'data_collection':data,
        'test_paths':tests,
        'baseline_status':old.get('الحالة','لم يتم التوثيق'),
        'stage01_status':status,
        'evidence_strength':'STATIC_ONLY — لا يوجد فحص SDK لهذا التسليم',
        'last_runtime_test':'غير متاح في بيئة إعداد ZIP',
        'permission_boundary':'مالك الجهاز محلياً؛ خدمة صلاحيات خادمية غير منفذة',
        'blocker':'Flutter analyze/test/build + اختبار RTL والمقاسات + مراجعة تفويض الخادم إن كان متصلاً',
    })

for req,cap,files,tests in [
    ('PH01-FOUND-ARCH','توصيف وحدات المصدر وحدود الخدمات','docs/phases/diagrams/c4_current_target.dot','tools/audit_phase01.py'),
    ('PH01-FOUND-DESIGN','توكنات التصميم وتهيئة تقليل الحركة','lib/app/design_tokens.dart','test/home_phase01_metric_widget_test.dart'),
    ('PH01-FOUND-MIGRATE','حراسة الإصدارات وحفظ Hive القديم','lib/core/home/home_layout_service.dart; lib/core/home/home_hub.dart','test/home_phase01_repository_test.dart'),
    ('PH01-FOUND-RESPONSIVE','تخطيطات phone/tablet/desktop محفوظة','lib/core/home/home_layout.dart; lib/features/home/home_layout_editor_screen.dart','test/home_phase01_layout_test.dart'),
    ('PH01-FOUND-PROVENANCE','مصادر المؤشرات الصحيحة','lib/core/home/home_metric_evidence.dart','test/home_phase01_metrics_test.dart'),
    ('PH01-FOUND-LIVE','تحديث القائمة والرئيسية من إصدار LocalStore','lib/features/home/home_screen.dart; lib/features/home/learner_dashboard_screen.dart','test/home_phase01_metric_widget_test.dart'),
]:
    rows.append({
        'requirement_id':req,'phase':'01','parent_id':'FOUNDATION','parent_name':'المعمارية',
        'module_name':cap,'capability':cap,'specific_controls':'قابلية الاختبار والحفظ والعودة',
        'acceptance':'اختبار Flutter وتوافق الجهاز والحفظ الفعلي','source_files':files,
        'data_collection':'Hive محلي / مشتقات بيانات','test_paths':tests,
        'baseline_status':'غير موجود كمهمة منفصلة في مصفوفة الـ134',
        'stage01_status':'كود موجود — غير معتمد تشغيلًا','evidence_strength':'STATIC_ONLY',
        'last_runtime_test':'غير متاح في بيئة إعداد ZIP',
        'permission_boundary':'محلي؛ لا تعميم للتفويض الخادمي',
        'blocker':'Flutter analyze/test/build + اختبارات مقاسات وذاكرة وملف Profile',
    })
fieldnames=list(rows[0])
with (OUT/'phase_01_requirements.csv').open('w',encoding='utf-8-sig',newline='') as f:
    w=csv.DictWriter(f,fieldnames=fieldnames);w.writeheader();w.writerows(rows)

def dot_quote(s):return json.dumps(str(s),ensure_ascii=False)
mapdot=[
 'digraph Sections {',
 ' graph [rankdir=LR, fontname="Noto Sans Arabic", bgcolor="#FBFCFF", pad="0.3", splines=polyline, nodesep="0.15", ranksep="0.8"];',
 ' node [fontname="Noto Sans Arabic", shape=box, style="filled,rounded", fontsize=11, penwidth=1, color="#D8E1F0", fillcolor="#FFFFFF", fontcolor="#18314F", margin="0.14,0.07"];',
 ' edge [color="#B6C6D7", arrowsize=0.5];',
 ' root [label="أكاديمية الآفاق الذكية\\n15 قسمًا • 134 فرعاً", fillcolor="#223F73",fontcolor="white",shape=box, fontsize=16];',
]
for s in catalog:
    nid=s['id']
    subs=len(s['children'])
    fill='#E8ECFF' if nid=='section_01' else '#EAF4FC'
    mapdot.append(f' {dot_quote(nid)} [label={dot_quote(s["title"]+f" ({subs})")}, fillcolor={dot_quote(fill)}];')
    mapdot.append(f' root -> {dot_quote(nid)};')
    for child in s['children']:
        mapdot.append(f' {dot_quote(child["id"])} [label={dot_quote(child["id"]+" | "+child["title"])}, fontsize=9, fillcolor="#FFFFFF"];')
        mapdot.append(f' {dot_quote(nid)} -> {dot_quote(child["id"])};')
mapdot.append('}')
(DIAGRAMS/'sections_15_134.dot').write_text('\n'.join(mapdot)+'\n',encoding='utf-8')

# SVG output is optional, but .dot sources are always kept for users.
if shutil.which('dot'):
    for dot in DIAGRAMS.glob('*.dot'):
        p=subprocess.run(['dot','-Tsvg',str(dot),'-o',str(dot.with_suffix('.svg'))],capture_output=True,text=True)
        if p.returncode!=0: raise SystemExit(f'Graphviz failed for {dot}: {p.stderr}')
print(json.dumps({'main_sections':len(catalog),'subsections':len(ids),
 'matrix_rows':len(rows),'diagram_sources':[x.name for x in DIAGRAMS.glob('*.dot')]},ensure_ascii=False))
