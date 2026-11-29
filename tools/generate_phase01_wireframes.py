#!/usr/bin/env python3
"""Editable, offline SVG wireframes for phase 01; illustrations, not UI test shots.

These views show intended hierarchy only. Actual behavior lives in Flutter.
"""
from pathlib import Path
from html import escape

out=Path(__file__).resolve().parents[1]/'docs/phases/diagrams'
out.mkdir(parents=True,exist_ok=True)

def render(name,w,h,sidebar,cols):
    parts=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" role="img" aria-label="تصور واجهة أكاديمية الآفاق الذكية {name}">',
      '<defs><linearGradient id="nav" x1="0" x2="1"><stop stop-color="#102b58"/><stop offset="1" stop-color="#243d86"/></linearGradient>',
      '<linearGradient id="hero" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#263b82"/><stop offset="1" stop-color="#694c93"/></linearGradient>',
      '<filter id="shadow"><feDropShadow dx="0" dy="5" stdDeviation="10" flood-color="#223047" flood-opacity=".09"/></filter></defs>',
      f'<rect width="{w}" height="{h}" fill="#f3f6fc"/>',
    ]
    def rect(x,y,width,height,color,r=14,stroke=None,shadow=False):
        parts.append(f'<rect x="{x}" y="{y}" width="{width}" height="{height}" rx="{r}" fill="{color}"'+(f' stroke="{stroke}"' if stroke else '')+(' filter="url(#shadow)"' if shadow else '')+'/>')
    def text(x,y,s,size=16,color='#183156',weight=500,anchor='end'):
        parts.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="Noto Sans Arabic, sans-serif" font-size="{size}" font-weight="{weight}" fill="{color}">{escape(str(s))}</text>')
    if sidebar:
        sidebar_w=232
        rect(w-sidebar_w,0,sidebar_w,h,'url(#nav)',0)
        text(w-28,45,'أكاديمية الآفاق الذكية',17,'#fff',700)
        text(w-30,77,'مركز القيادة',12,'#bfd6fc')
        labels=['⌂  الرئيسية','◈  الأكاديمية','▣  قاعة التعلم','▥  الملخصات','⬡  المختبرات','▤  الاختبارات','▦  المكتبة','▣  التقويم']
        for i,label in enumerate(labels):
            y=125+i*51
            if i==0:rect(w-sidebar_w+14,y-25,sidebar_w-28,39,'#4a6daf',9)
            text(w-27,y,label,13,'#fff' if i==0 else '#c9dafa',600 if i==0 else 400)
        x0=27; usable=w-sidebar_w-54
    else:
        x0=20 if w<500 else 26; usable=w-2*x0
    rect(x0,17,usable,62,'#fff',15,shadow=True)
    text(x0+usable-22,57,'الرئيسية • مركز القيادة التعليمية',17 if w<500 else 21,'#1e335b',750)
    if w>500:text(x0+25,57,'بحث  /  تصميم  /  تنبيهات',12,'#7084a7',400,'start')
    rect(x0,98,usable,120,'url(#hero)',21,shadow=True)
    text(x0+usable-22,139,'ليلة هادئة ✨',22,'#fff',800)
    text(x0+usable-22,174,'مساحة تعلمك وخطتك اليوم',13,'#dfe9ff',400)
    text(x0+usable-22,199,'البيانات ستظهر بعد إضافتها — لا قيم افتراضية مضللة',10,'#dfe9ff',400)
    y=236; g=12
    cardwidth=(usable-g*(cols-1))/cols
    cards=[('الدروس المكتملة','— / —','معرّفات الدروس الفعلية'),('إنجاز المهام','— / —','stage3_study_plan'),('المهام المتأخرة','—','تواريخ الخطة الفعلية'),('دقائق التركيز','—','سجلات مؤقت التركيز')]
    for i,(title,val,source) in enumerate(cards):
        ix=i%cols;row=i//cols;cx=x0+ix*(cardwidth+g);cy=y+row*142
        rect(cx,cy,cardwidth,130,'#fff',16,shadow=True)
        text(cx+cardwidth-16,cy+33,title,13,'#385478',600)
        text(cx+cardwidth-16,cy+83,val,24,'#344b9e',750)
        text(cx+cardwidth-16,cy+111,source,9,'#7b8da6',400)
    line_y=y+((4+cols-1)//cols)*142+8
    rect(x0,line_y,usable,139,'#fff',18,shadow=True)
    text(x0+usable-18,line_y+34,'خطة اليوم',18,'#233f73',700)
    text(x0+usable-18,line_y+65,'لا توجد مهام بعد؛ أضف مهمة لبدء التخطيط',13,'#6d819f')
    rect(x0+15,line_y+91,156,33,'#dce7ff',9)
    text(x0+147,line_y+114,'+  إضافة مهمة',11,'#254480',700)
    ly=line_y+154
    rect(x0,ly,usable,140,'#fff',18,shadow=True)
    text(x0+usable-18,ly+34,'توصيات التعلم',18,'#233f73',700)
    text(x0+usable-18,ly+67,'تُحسب من الدروس والمهام والتقييمات المحفوظة',12,'#647b9a')
    text(x0+usable-18,ly+100,'الاقتراح لا يغير بياناتك دون موافقة',12,'#647b9a')
    if w<500:
        rect(x0,h-66,usable,55,'#fff',17,shadow=True)
        text(w/2,h-32,'الرئيسية      الخطة      التقارير      التصميم',13,'#5168a0',600,'middle')
    parts.append('</svg>')
    path=out/f'home_wireframe_{name}.svg';path.write_text('\n'.join(parts),encoding='utf-8')
    print(path.name)

render('mobile',420,1110,False,2)
render('tablet',800,1020,False,2)
render('desktop',1440,940,True,4)
