#!/usr/bin/env python3
"""Structural gate ONLY. It does not substitute for dart analyze/flutter test."""
from pathlib import Path
import csv, json, re, sys, xml.etree.ElementTree as ET
root = Path(__file__).resolve().parents[1]
issues = []

def checked(ok, description):
    if ok:
        print('PASS:', description)
    else:
        print('FAIL:', description)
        issues.append(description)

catalog = json.loads((root/'assets/data/sections_seed.json').read_text())['sections']
ids = [child['id'] for section in catalog for child in section['children']]
checked(len(catalog)==15 and len(ids)==134 and len(set(ids))==134,
    '15 main sections / 134 uniquely identified child modules')
with (root/'docs/specification/TRACEABILITY_134.csv').open(encoding='utf-8-sig') as f:
    rows = list(csv.DictReader(f))
checked(len(rows)==134 and {r['requirement_id'] for r in rows}==set(ids),
    'every catalog module has one requirement mapping')
checked(all(x['title'].strip() for x in rows), 'all requirement labels nonempty')
for f in [root/'web/manifest.json', root/'assets/data/project_scope.json',
          root/'docs/specification/TRACEABILITY_134.json']:
    json.loads(f.read_text(encoding='utf-8'))
checked(True, 'three JSON manifests parse')
ET.parse(root/'android/app/src/main/res/drawable/ic_launcher.xml')
checked(True, 'Android launcher vector parses as XML')
required = [root/'web/favicon.png', root/'web/icons/Icon-192.png',
            root/'web/icons/Icon-512.png', root/'assets/branding/smart_horizons_mark.svg']
checked(all(f.is_file() and f.stat().st_size>100 for f in required),
    'vector and raster web identity assets exist')
checked('source.zip' not in (root/'web/index.html').read_text(),
    'public web splash does not advertise source-code download')
checked((root/'pubspec.yaml').read_text().count('version: 3.68.0+68')==1,
    'Flutter project version increment is present')
# A conservative delimiter parser for changed Dart files; Dart analysis is still needed.
modified = ['lib/app/brand/academy_brand.dart','lib/core/catalog/catalog_search.dart',
 'lib/features/home/global_command_palette.dart','lib/features/home/widgets/academy_hero.dart',
 'lib/features/home/home_screen.dart','lib/app/appearance.dart',
 'lib/core/home/home_hub.dart','lib/core/home/home_event_log.dart',
 'lib/core/learning/plan_session_sync.dart', 'test/catalog_search_v368_test.dart',
 'test/academy_brand_v368_widget_test.dart','test/catalog_scope_v368_test.dart']
def delimiters(src):
    stack=[]; i=0; quote=None; triple=False; comments=0; line=False
    closing={')':'(',']':'[','}':'{'}
    while i<len(src):
        ch=src[i]; n=src[i:i+2]
        if line:
            if ch=='\n': line=False
            i+=1;continue
        if comments:
            if n=='/*':comments+=1;i+=2;continue
            if n=='*/':comments-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\':i+=2;continue
            if triple and src[i:i+3]==quote*3:quote=None;triple=False;i+=3;continue
            if not triple and ch==quote:quote=None;i+=1;continue
            i+=1;continue
        if n=='//':line=True;i+=2;continue
        if n=='/*':comments=1;i+=2;continue
        if ch in ('"',"'"):
            quote=ch;triple=src[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{':stack.append(ch)
        if ch in closing:
            if not stack or stack.pop()!=closing[ch]:return False
        i+=1
    return not stack and quote is None and not comments
for name in modified:
    f=root/name
    checked(f.is_file() and delimiters(f.read_text(encoding='utf-8')),
        f'balanced Dart delimiters: {name}')
print(f'STATIC GATE: {len(issues)} issue(s)')
sys.exit(1 if issues else 0)
