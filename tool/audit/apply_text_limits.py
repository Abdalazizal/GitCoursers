#!/usr/bin/env python3
"""One-off codemod (V6.207 phase 4): bound every unbounded text field.

Adds LengthLimitingTextInputFormatter(TextLimits.short|long|bulk) to each
TextField/TextFormField that has neither maxLength nor a length formatter,
merging into an existing literal inputFormatters list. Fields whose
inputFormatters is not a literal list are reported, not changed.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from screen_review import call_spans, files, ROOT  # noqa: E402

BULK = re.compile(r'JSON|CSV|ICS|XLSX|استيراد|الصق|لصق|نسخة احتياطية|النسخة الاحتياطية|backup|import|payload|Markdown|ماركداون|حزمة', re.I)
MULTI = re.compile(r'maxLines:\s*(null|[2-9]|\d{2,})|minLines:|expands:\s*true|keyboardType:\s*TextInputType\.multiline')


def kind(call):
    if BULK.search(call):
        return 'bulk'
    return 'long' if MULTI.search(call) else 'short'


changed, skipped = 0, []
for f in files():
    path = os.path.join(ROOT, f)
    src = open(path, encoding='utf-8').read()
    edits = []
    for name in ('TextField', 'TextFormField'):
        for a, b in call_spans(src, name):
            call = src[a:b]
            if ('maxLength' in call or 'LengthLimitingTextInputFormatter' in call or
                    'review-ok' in call or re.search(r'readOnly:\s*true|enabled:\s*false', call)):
                continue
            limiter = f'LengthLimitingTextInputFormatter(TextLimits.{kind(call)})'
            m = re.search(r'inputFormatters:\s*(const\s*)?\[', call)
            if m:
                pos = a + m.end()
                edits.append((pos, pos, limiter + ', '))
                if m.group(1):  # const list: drop const (limiter is const-capable, keep simple)
                    edits.append((a + m.start(1), a + m.end(1), ''))
            elif 'inputFormatters:' in call:
                skipped.append((f, src.count('\n', 0, a) + 1))
                continue
            else:
                pos = a + len(name) + 1
                edits.append((pos, pos, f'inputFormatters: [{limiter}], '))
    if not edits:
        continue
    for s, e, text in sorted(edits, reverse=True):
        src = src[:s] + text + src[e:]
    rel_limits = os.path.relpath(os.path.join(ROOT, 'lib/app/text_limits.dart'), os.path.dirname(path))
    imports = []
    if "package:flutter/services.dart" not in src:
        imports.append("import 'package:flutter/services.dart';")
    if 'text_limits.dart' not in src:
        imports.append(f"import '{rel_limits}';")
    if imports:
        first = src.index('import ')
        src = src[:first] + '\n'.join(imports) + '\n' + src[first:]
    open(path, 'w', encoding='utf-8').write(src)
    changed += len([x for x in edits if x[2]])
print('limits added', changed, 'skipped', skipped)
