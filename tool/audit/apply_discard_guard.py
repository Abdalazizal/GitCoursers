#!/usr/bin/env python3
"""Codemod (V6.207 directive 3, forms axis): wrap form dialogs in
DiscardChangesGuard.

For every `horizonShowDialog` / `showSettledDialog` / `showDialog` call whose
builder is an expression (`builder: (c) => ...`) and whose content uses text
controllers declared as locals of the enclosing method, the builder result is
wrapped:

    builder: (c) => DiscardChangesGuard(controllers: [a, b], child: ...)

so an outside tap or back gesture asks before discarding typed text. Calls
already guarded, or without such controllers, are left unchanged.

    python3 tool/audit/apply_discard_guard.py && dart format <files>
"""
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
CALL = re.compile(r'(?<![\w.])(horizonShowDialog|showSettledDialog|showDialog)(<[^>(]*(?:<[^>(]*>)?[^>(]*>)?\(')
METHOD = re.compile(r'(?m)^  (?:static\s+)?(?:Future<[^\n]*?>|void|Widget|bool|String\??)\s+\w+\(')


def skip_string(src, i):
    q = src[i]
    triple = src[i:i + 3] == q * 3
    if triple:
        end = src.find(q * 3, i + 3)
        return end + 3
    i += 1
    while i < len(src) and src[i] != q:
        if src[i] == '\\':
            i += 1
        i += 1
    return i + 1


def close_of(src, open_idx):
    depth, i = 0, open_idx
    while i < len(src):
        c = src[i]
        if c in '\'"':
            i = skip_string(src, i)
            continue
        if c in '([{':
            depth += 1
        elif c in ')]}':
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError('unbalanced')


def expr_end(src, start, limit):
    """End of the expression starting at `start` (stops at a top-level , or closer)."""
    depth, i = 0, start
    while i < limit:
        c = src[i]
        if c in '\'"':
            i = skip_string(src, i)
            continue
        if c in '([{':
            depth += 1
        elif c in ')]}':
            if depth == 0:
                return i
            depth -= 1
        elif c == ',' and depth == 0:
            return i
        i += 1
    return limit


def rewrite(src):
    edits = []
    for m in CALL.finditer(src):
        open_idx = m.end() - 1
        try:
            close = close_of(src, open_idx)
        except ValueError:
            continue
        call = src[m.start():close]
        if 'DiscardChangesGuard' in call:
            continue
        b = re.search(r'builder:\s*\(\s*\w*\s*\)\s*=>\s*', call)
        if not b:
            continue
        starts = [x.start() for x in METHOD.finditer(src, 0, m.start())]
        if not starts:
            continue
        window = src[starts[-1]:m.start()]
        names = re.findall(r'final\s+(\w+)\s*=\s*TextEditingController\(', window)
        names += re.findall(r',\s*(\w+)\s*=\s*TextEditingController\(', window)
        used = [n for n in dict.fromkeys(names) if re.search(r'controller:\s*' + n + r'\b', call)]
        if not used:
            continue
        a = m.start() + b.end()
        e = expr_end(src, a, close)
        expr = src[a:e].rstrip()
        e = a + len(expr)
        edits.append((a, e, f"DiscardChangesGuard(controllers: [{', '.join(used)}], child: {expr})"))
    # Apply from the end; skip edits nested inside an earlier edit's span.
    out, last = src, len(src) + 1
    for a, e, new in sorted(edits, key=lambda x: x[0], reverse=True):
        if e > last:
            continue
        out = out[:a] + new + out[e:]
        last = a
    return out, len(edits)


def main():
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib/features'], cwd=ROOT, text=True).split()
             if f.endswith('.dart')]
    changed = []
    for f in files:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        out, n = rewrite(src)
        if not n or out == src:
            continue
        if 'discard_changes_guard.dart' not in out:
            rel = os.path.relpath(os.path.join(ROOT, 'lib/app/widgets/discard_changes_guard.dart'), os.path.dirname(path))
            i = out.index('import ')
            out = out[:i] + f"import '{rel}';\n" + out[i:]
        open(path, 'w', encoding='utf-8').write(out)
        changed.append((f, n))
    for f, n in changed:
        print(f, n)
    print('files', len(changed), 'dialogs', sum(n for _, n in changed), file=sys.stderr)


if __name__ == '__main__':
    main()
