#!/usr/bin/env python3
"""Codemod (V6.207 directive 3, axis 10): every DropdownButtonFormField gets
`isExpanded: true`.

A form dropdown always sits in a bounded width (InputDecorator requires it),
so expanding is safe; without it a long option label overflows the field on
narrow phones or with large text instead of being truncated. Raw
DropdownButton widgets are left alone because they may sit in unbounded rows.

    python3 tool/audit/apply_dropdown_expanded.py && dart format <files>
"""
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))


def spans(src, name):
    for m in re.finditer(r'(?<![\w.])' + name + r'(<[^>(]*>)?\(', src):
        depth, i = 0, m.end() - 1
        while i < len(src):
            c = src[i]
            if c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
                if depth == 0:
                    yield m.end(), i + 1
                    break
            elif c in '\'"':
                q = c
                i += 1
                while i < len(src) and src[i] != q:
                    if src[i] == '\\':
                        i += 1
                    i += 1
            i += 1


def main():
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib'], cwd=ROOT, text=True).split()
             if f.endswith('.dart')]
    changed = []
    for f in files:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        inserts = [open_end for open_end, end in spans(src, 'DropdownButtonFormField')
                   if 'isExpanded' not in src[open_end:end]]
        if not inserts:
            continue
        for pos in sorted(inserts, reverse=True):
            src = src[:pos] + 'isExpanded: true, ' + src[pos:]
        open(path, 'w', encoding='utf-8').write(src)
        changed.append(f)
    print('\n'.join(changed))


if __name__ == '__main__':
    main()
