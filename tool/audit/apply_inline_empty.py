#!/usr/bin/env python3
"""Codemod (V6.207 unification): bare "nothing here" texts become the shared
HorizonInlineEmpty line.

A `Text('لا توجد ...')` / `Text('لا يوجد ...')` that follows an `isEmpty`
check (within two lines) is replaced by `HorizonInlineEmpty('...')` (style
dropped: the component sets it; textAlign kept). Titles of styled list rows
(HorizonListRow) are left as they are.

    python3 tool/audit/apply_inline_empty.py && dart format <files>
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(__file__))
import dart_scan as D  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
MSG = re.compile(r"^\s*(r?'لا (?:توجد|يوجد)[^'\n]*'|r?\"لا (?:توجد|يوجد)[^\"\n]*\")\s*$")


def rewrite(src):
    edits = []
    for start, open_paren, end in D.calls(src, 'Text'):
        args = D.top_level_args(src, open_paren, end)
        if not args or args[0][0] is not None:
            continue
        literal = src[args[0][1]:args[0][2]]
        if not MSG.match(literal):
            continue
        before = src[max(0, start - 260):start]
        if 'isEmpty' not in '\n'.join(before.split('\n')[-3:]):
            continue
        if re.search(r'HorizonListRow\(\s*(?:\w+:\s*[^,]*,\s*)*title:\s*(?:const\s+)?$', before):
            continue
        extra = ''
        for name, a, b in args[1:]:
            if name == 'textAlign':
                extra = ', textAlign: ' + src[a:b].strip()
        edits.append((start, end, f'HorizonInlineEmpty({literal.strip()}{extra})'))
    out = src
    for a, b, new in sorted(edits, reverse=True):
        out = out[:a] + new + out[b:]
    return out, len(edits)


def main():
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib/features', 'lib/app'], cwd=ROOT, text=True).split()
             if f.endswith('.dart') and not f.endswith('horizon_surfaces.dart')]
    total = 0
    for f in files:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        out, n = rewrite(src)
        if not n:
            continue
        if 'horizon_surfaces.dart' not in out:
            rel = os.path.relpath(os.path.join(ROOT, 'lib/app/widgets/horizon_surfaces.dart'), os.path.dirname(path))
            i = out.index('import ')
            out = out[:i] + f"import '{rel}';\n" + out[i:]
        open(path, 'w', encoding='utf-8').write(out)
        total += n
        print(f, n)
    print('replaced', total, file=sys.stderr)


if __name__ == '__main__':
    main()
