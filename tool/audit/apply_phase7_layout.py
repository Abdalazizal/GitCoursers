#!/usr/bin/env python3
"""Codemod (V6.207 phase 7): the layout fixes found on a real phone.

  AppBar(...)                       -> AcademyAppBar(...)
      same parameters; icon actions that do not fit move into «المزيد».
  floatingActionButton: X           -> floatingActionButton: autoHideFab(X)
      the floating button steps aside while the reader scrolls down.
  Wrap(children: [buttons only])    -> HorizonFlow(...)
  Wrap(children: [static Chips])    -> HorizonFlow(...)
      even columns instead of ragged lines. Only wraps whose literal
      children are all buttons, or all plain Chip(...), and that use no
      parameter other than children/spacing/runSpacing/alignment.
  Chip(...) inside those grids      -> HorizonInfoChip(...)
      a read-only fact drawn as a calm tile that fills its cell.

    python3 tool/audit/apply_phase7_layout.py && dart format lib
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(__file__))
from dart_scan import (calls, is_string_start, skip_code_until,  # noqa: E402
                       skip_comment, skip_string, top_level_args)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
WIDGETS = 'lib/app/widgets'
SKIP = {f'{WIDGETS}/academy_app_bar.dart', f'{WIDGETS}/horizon_auto_hide_fab.dart',
        f'{WIDGETS}/horizon_flow.dart', f'{WIDGETS}/horizon_info_chip.dart'}
BUTTONS = {'FilledButton', 'FilledButton.icon', 'FilledButton.tonal', 'FilledButton.tonalIcon',
           'OutlinedButton', 'OutlinedButton.icon', 'TextButton', 'TextButton.icon',
           'ElevatedButton', 'ElevatedButton.icon'}
HEAD = re.compile(r'^(?:const\s+)?([A-Za-z_]\w*(?:\.\w+)?)\s*[(<]')
WRAP_PARAMS = {'children', 'spacing', 'runSpacing', 'alignment'}


def elements(src, value_start):
    """Top-level elements of the list literal starting at value_start."""
    i0 = src.index('[', value_start)
    end = skip_code_until(src, i0 + 1, ']')
    out, i, start = [], i0 + 1, i0 + 1
    while i < end:
        if src.startswith('//', i) or src.startswith('/*', i):
            i = skip_comment(src, i)
            continue
        if is_string_start(src, i):
            i = skip_string(src, i)
            continue
        c = src[i]
        if c in '([{':
            i = skip_code_until(src, i + 1, {'(': ')', '[': ']', '{': '}'}[c]) + 1
            continue
        if c == ',':
            out.append(src[start:i].strip())
            start = i + 1
        i += 1
    if src[start:end].strip():
        out.append(src[start:end].strip())
    return out


def kind(element):
    # Drop collection-if/for prefixes; a spread is not a single widget.
    e = element
    while True:
        m = re.match(r'^(if|for)\s*\(', e)
        if not m:
            break
        close = skip_code_until(e, m.end(), ')')
        e = e[close + 1:].strip()
        if e.startswith('...'):
            return '?'
    if e.startswith('...') or ' else ' in e:
        return '?'
    m = HEAD.match(e)
    return m.group(1) if m else '?'


def flow_candidate(src, open_paren, end):
    args = top_level_args(src, open_paren, end)
    names = {a[0] for a in args}
    if None in names or not names <= WRAP_PARAMS or 'children' not in names:
        return False
    value_start = next(a[1] for a in args if a[0] == 'children')
    if not src[value_start:].lstrip().startswith('['):
        return False
    kinds = {kind(e) for e in elements(src, value_start)}
    if not kinds or '?' in kinds:
        return False
    if kinds <= BUTTONS:
        return True
    if kinds == {'Chip'}:
        # Only display chips: none with a delete action.
        body = src[value_start:end]
        return 'onDeleted' not in body
    return False


def transform(src):
    out = re.sub(r'(?<![\w.])AppBar(?=\s*\()', 'AcademyAppBar', src)
    # Floating action buttons, innermost-safe: wrap each argument value.
    edits = []
    for _, open_paren, end in calls(out, 'Scaffold'):
        for name, a, b in top_level_args(out, open_paren, end):
            if name == 'floatingActionButton':
                value = out[a:b].strip()
                if not value.startswith('autoHideFab('):
                    edits.append((a, b, f' autoHideFab({value})'))
    for a, b, text in sorted(edits, reverse=True):
        out = out[:a] + text + out[b:]
    edits = []
    for start, open_paren, end in calls(out, 'Wrap'):
        if flow_candidate(out, open_paren, end):
            edits.append((start, open_paren))
    for start, open_paren in sorted(edits, reverse=True):
        head = out[start:open_paren]
        out = out[:start] + head.replace('Wrap', 'HorizonFlow') + out[open_paren:]
    # Display chips inside an even grid fill their cell as fact tiles.
    edits = []
    for _, open_paren, end in calls(out, 'HorizonFlow'):
        for start, _, _ in calls(out[open_paren:end], 'Chip'):
            edits.append(open_paren + start)
    for start in sorted(set(edits), reverse=True):
        out = out[:start] + 'HorizonInfoChip' + out[start + len('Chip'):]
    return out


def add_import(out, path, target):
    name = os.path.basename(target)
    if name in out:
        return out
    rel = os.path.relpath(os.path.join(ROOT, target), os.path.dirname(path))
    i = out.index('import ')
    return out[:i] + f"import '{rel}';\n" + out[i:]


def main():
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib'], cwd=ROOT, text=True).split()
             if f.endswith('.dart') and f not in SKIP]
    totals = {'appbar': 0, 'fab': 0, 'flow': 0, 'files': 0}
    for f in files:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        out = transform(src)
        if out == src:
            continue
        a = len(re.findall(r'(?<![\w.])AcademyAppBar\(', out)) - len(re.findall(r'(?<![\w.])AcademyAppBar\(', src))
        b = out.count('autoHideFab(') - src.count('autoHideFab(')
        c = len(re.findall(r'(?<![\w.])HorizonFlow\(', out)) - len(re.findall(r'(?<![\w.])HorizonFlow\(', src))
        d = len(re.findall(r'(?<![\w.])HorizonInfoChip\(', out)) - len(re.findall(r'(?<![\w.])HorizonInfoChip\(', src))
        totals['appbar'] += a
        totals['fab'] += b
        totals['flow'] += c
        totals['files'] += 1
        if a:
            out = add_import(out, path, f'{WIDGETS}/academy_app_bar.dart')
        if b:
            out = add_import(out, path, f'{WIDGETS}/horizon_auto_hide_fab.dart')
        if c:
            out = add_import(out, path, f'{WIDGETS}/horizon_flow.dart')
        if d:
            totals['infochip'] = totals.get('infochip', 0) + d
            out = add_import(out, path, f'{WIDGETS}/horizon_info_chip.dart')
        open(path, 'w', encoding='utf-8').write(out)
    print(totals)


if __name__ == '__main__':
    main()
