#!/usr/bin/env python3
"""Post-processes a sweep run: entry ids, generic-template detection, grey
error-screen ratio, and benign matches of the error pattern.

    python3 tool/functional_sweep/classify.py <sweep_output_dir>

A release-mode Flutter error widget is a flat grey box (196,196,196) and is
not reported in the browser console, so screenshots are measured instead.
"""
import json
import os
import re
import sys

from PIL import Image

out = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
sections = json.load(open(os.path.join(here, 'sections.json'), encoding='utf-8'))
ids = {(s['section'], c['title']): (s['id'], c['id']) for s in sections for c in s['children']}
# Matches of the error pattern that are not errors (each checked on its
# screenshot): zero-valued data-quality counters such as «تواريخ غير صالحة 0»,
# and the retry screen's instruction «أعد الأسئلة التي أخطأت فيها».
BENIGN = re.compile(r'غير صالحة?\s+0\b|الأسئلة التي أخطأت فيها')
results = json.load(open(os.path.join(out, 'results.json'), encoding='utf-8'))
for r in results:
    sid, cid = ids[(r['section'], r['child'])]
    r['id'] = cid
    r['generic'] = any('نسخ سجلات القسم بصيغة JSON' in x for x in r.get('sample', []))
    real = [t for t in r.get('errorTexts', []) if not BENIGN.search(t)]
    if len(real) != len(r.get('errorTexts', [])):
        r['benignErrorTexts'] = [t for t in r['errorTexts'] if BENIGN.search(t)]
        r['errorTexts'] = real
    img = Image.open(os.path.join(out, f'{sid}_{cid}.jpg')).convert('RGB').resize((341, 225))
    raw = img.tobytes()
    n = len(raw) // 3
    grey = sum(1 for i in range(0, len(raw), 3)
               if all(abs(v - 196) <= 6 for v in raw[i:i + 3]))
    r['grey'] = round(grey / n, 3)
json.dump(results, open(os.path.join(out, 'results.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
bad = [r for r in results if not r['opened'] or r.get('consoleErrors') or r.get('errorTexts') or r['grey'] > 0.02]
print(json.dumps({'entries': len(results), 'opened': sum(r['opened'] for r in results),
                  'generic': sum(r['generic'] for r in results),
                  'cloud_notice': sum(1 for r in results if r.get('cloudTexts')),
                  'grey_over_2pct': [r['id'] for r in results if r['grey'] > 0.02],
                  'problems': [(r['id'], r['child']) for r in bad],
                  'median_ms': sorted(r.get('ms', 0) for r in results)[len(results) // 2],
                  'max_ms': max(r.get('ms', 0) for r in results)}, ensure_ascii=False))
