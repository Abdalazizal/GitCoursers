#!/usr/bin/env python3
"""Codemod (V6.207 unification): fixed corner radii follow the user's corner
setting.

`BorderRadius.circular(N)` with 6 <= N <= 32 in lib/features becomes
`AcademyDesignMetrics.scaled(context, N)`, which is exactly N at the default
corner setting (18) and grows or shrinks with the setting the user picks in
the appearance centre. The hierarchy (small chips, large cards) is kept.

Sites where `context` is not in scope or the expression must stay constant
are found with the analyzer and restored automatically, then reported.

    python3 tool/audit/apply_radius_scale.py
"""
import collections
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PATTERN = re.compile(r'BorderRadius\.circular\((\d{1,2}(?:\.\d+)?)\)')
IMPORT = 'academy_design_metrics.dart'
FLUTTER = os.environ.get('FLUTTER', 'flutter')


def lib_files():
    return [f for f in subprocess.check_output(['git', 'ls-files', 'lib/features'], cwd=ROOT, text=True).split()
            if f.endswith('.dart')]


def replacement(m):
    value = float(m.group(1))
    if not 6 <= value <= 32:
        return m.group(0)
    return f'AcademyDesignMetrics.scaled(context, {m.group(1)})'


def analyzer_errors():
    out = subprocess.run([FLUTTER, 'analyze', '--no-pub'], cwd=ROOT, capture_output=True, text=True).stdout
    found = collections.defaultdict(set)
    for line in out.splitlines():
        m = re.search(r'error • .* • (lib/[^:]+\.dart):(\d+):\d+ •', line)
        if m:
            found[m.group(1)].add(int(m.group(2)))
    return found


def main():
    touched = []
    for f in lib_files():
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        out = PATTERN.sub(replacement, src)
        if out == src:
            continue
        if IMPORT not in out:
            rel = os.path.relpath(os.path.join(ROOT, 'lib/app/widgets', IMPORT), os.path.dirname(path))
            i = out.index('import ')
            out = out[:i] + f"import '{rel}';\n" + out[i:]
        open(path, 'w', encoding='utf-8').write(out)
        touched.append(f)
    # Restore the lines the analyzer rejects (no `context`, or const needed),
    # a few rounds because one restore can reveal the next.
    restored = 0
    for _ in range(6):
        errors = analyzer_errors()
        if not errors:
            break
        for f, lines in errors.items():
            path = os.path.join(ROOT, f)
            src = open(path, encoding='utf-8').read().split('\n')
            for n in lines:
                for k in range(max(0, n - 4), min(len(src), n + 3)):
                    new = re.sub(r'AcademyDesignMetrics\.scaled\(context, (\d{1,2}(?:\.\d+)?)\)',
                                 r'BorderRadius.circular(\1)', src[k])
                    if new != src[k]:
                        restored += 1
                        src[k] = new
            open(path, 'w', encoding='utf-8').write('\n'.join(src))
    for f in touched:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        if 'AcademyDesignMetrics.' not in src.replace("import '", ''):
            src = re.sub(r"import '[^']*" + re.escape(IMPORT) + "';\n", '', src)
            open(path, 'w', encoding='utf-8').write(src)
    left = sum(open(os.path.join(ROOT, f), encoding='utf-8').read().count('AcademyDesignMetrics.scaled(') for f in touched)
    print({'files': len(touched), 'scaled': left, 'restored': restored, 'errors_left': sum(len(v) for v in analyzer_errors().values())})


if __name__ == '__main__':
    main()
