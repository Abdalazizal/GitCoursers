"""Routes caught errors shown in text through describeError (V6.207 phase 7).

Screens printed the raw error after their own Arabic lead-in, for example
'تعذر التحميل: $e', so a phone showed «Bad state: …» or a long Firebase
message. Inside every `catch (name ...)` block this rewrites, in string
literals only, `$name`, `${name}` and `${name.toString()}` to
`${describeError(name)}`; it also rewrites `${snapshot.error}` style
interpolations anywhere. It leaves alone:

* a literal that is nothing but the error ('$e'): code that inspects the
  raw text (`'$e'.contains(...)`) keeps working;
* a literal followed by `.` (a method called on the text);
* raw strings, and literals passed to print/debugPrint/log, so logs keep
  the full technical detail.

Usage: python3 tool/audit/apply_error_text.py [--dry-run] [--whole]
(--whole runs pass 2, described below.)
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from dart_scan import is_string_start, skip_code_until, skip_comment, skip_string  # noqa: E402

# `catch (e)`, and the error callbacks `.catchError((Object e) {` and
# `onError: (e) {` (block bodies only).
CATCH = re.compile(r'(?:\bcatch\s*\(|\bcatchError\(\s*\(|\bonError:\s*\()\s*(?:Object\??\s+|dynamic\s+)?([A-Za-z_]\w*)')
LOG_BEFORE = re.compile(r'(?:debugPrint|print|log|debugPrintStack|logger\.\w+|Logger\.\w+)\(\s*$')
SNAPSHOT = re.compile(r'\$\{(snapshot|snap|async)\.error\}')
TARGET = 'lib/core/errors/academy_error_text.dart'


def literals(src, start, end):
    i = start
    while i < end:
        if src.startswith('//', i) or src.startswith('/*', i):
            i = skip_comment(src, i)
            continue
        if is_string_start(src, i):
            j = skip_string(src, i)
            yield i, j
            i = j
            continue
        i += 1


def rewrite_literal(lit, names):
    if lit.startswith('r'):
        return lit
    body = lit.strip('\'"')
    for n in names:
        if body in ('$' + n, '${' + n + '}'):
            return lit
    out = lit
    for n in names:
        out = re.sub(r'(?<!\\)\$\{' + n + r'(?:\.toString\(\))?\}', '${describeError(' + n + ')}', out)
        out = re.sub(r'(?<![\\\w])\$' + n + r'(?![\w])', '${describeError(' + n + ')}', out)
    return out


def process(path):
    src = open(path, encoding='utf-8').read()
    wanted = {}  # literal start -> (end, names)
    for m in CATCH.finditer(src):
        name = m.group(1)
        close = skip_code_until(src, m.end(), ')')
        k = close + 1
        while k < len(src) and src[k].isspace():
            k += 1
        if k >= len(src) or src[k] != '{':
            continue
        body_end = skip_code_until(src, k + 1, '}')
        for s, e in literals(src, k + 1, body_end):
            if e < len(src) and src[e] == '.':
                continue
            if LOG_BEFORE.search(src[max(0, s - 40):s]):
                continue
            prev = wanted.get(s, (e, set()))
            wanted[s] = (e, prev[1] | {name})
    out, last, changed = [], 0, 0
    for s in sorted(wanted):
        e, names = wanted[s]
        if s < last:
            continue
        lit = src[s:e]
        new = rewrite_literal(lit, sorted(names))
        if new != lit:
            changed += 1
        out.append(src[last:s])
        out.append(new)
        last = e
    out.append(src[last:])
    text = ''.join(out)
    text, n = SNAPSHOT.subn(lambda m: '${describeError(' + m.group(1) + '.error)}', text)
    changed += n
    if not changed:
        return 0
    if 'academy_error_text.dart' not in text:
        rel = os.path.relpath(TARGET, os.path.dirname(path)).replace(os.sep, '/')
        imports = list(re.finditer(r"^import [^;]+;\s*$", text, re.M))
        line = "import '" + rel + "';\n"
        if imports:
            at = imports[-1].end()
            text = text[:at] + '\n' + line.rstrip('\n') + text[at:]
        else:
            text = line + text
    if '--dry-run' not in sys.argv:
        open(path, 'w', encoding='utf-8').write(text)
    return changed


def main():
    total = files = 0
    for root, _, names in os.walk('lib'):
        for f in names:
            if not f.endswith('.dart'):
                continue
            p = os.path.join(root, f)
            if p.endswith('academy_error_text.dart'):
                continue
            n = process(p)
            if n:
                files += 1
                total += n
    print(f'literals rewritten: {total}, files: {files}')


if __name__ == '__main__' and '--whole' not in sys.argv:
    main()


# Pass 2: a literal that is only the error ('$e', or e.toString()) but goes
# straight to the screen: assigned to an existing display field
# (`_error = '$e'`, not a `final`/`var` local that code may inspect), or
# passed alone to a toast, a notice or a Text.
SHOW_CALL = r'(?:_toast|_notice|_snack|_showMessage|_show|Text)'


def process_whole(path):
    src = open(path, encoding='utf-8').read()
    spans = []
    for m in CATCH.finditer(src):
        name = m.group(1)
        close = skip_code_until(src, m.end(), ')')
        k = close + 1
        while k < len(src) and src[k].isspace():
            k += 1
        if k >= len(src) or src[k] != '{':
            continue
        spans.append((k + 1, skip_code_until(src, k + 1, '}'), name))
    edits = []
    for start, end, n in spans:
        raw = r"(?:'\$" + n + r"'|'\$\{" + n + r"\}'|\b" + n + r"\.toString\(\))"
        body = src[start:end]
        for m in re.finditer(r'(?<![\w.])((?:this\.)?_?\w+)\s*=\s*' + raw + r'(?!\.)', body):
            line_start = body.rfind('\n', 0, m.start()) + 1
            before = body[line_start:m.start()]
            if re.search(r'\b(final|var|String|const)\s*\??\s*$', before):
                continue
            s = start + m.start() + m.group(0).index(m.group(0).split('=', 1)[1].lstrip())
            edits.append((s, start + m.end(), 'describeError(' + n + ')'))
        for m in re.finditer(r'\b' + SHOW_CALL + r'\(\s*(' + raw + r')\s*\)', body):
            edits.append((start + m.start(1), start + m.end(1), 'describeError(' + n + ')'))
    if not edits:
        return 0
    edits.sort()
    out, last = [], 0
    for s, e, new in edits:
        if s < last:
            continue
        out.append(src[last:s])
        out.append(new)
        last = e
    out.append(src[last:])
    text = ''.join(out)
    if 'academy_error_text.dart' not in text:
        rel = os.path.relpath(TARGET, os.path.dirname(path)).replace(os.sep, '/')
        imports = list(re.finditer(r"^import [^;]+;\s*$", text, re.M))
        line = "import '" + rel + "';"
        at = imports[-1].end() if imports else 0
        text = text[:at] + '\n' + line + text[at:]
    if '--dry-run' not in sys.argv:
        open(path, 'w', encoding='utf-8').write(text)
    return len(edits)


if __name__ == '__main__' and '--whole' in sys.argv:
    total = files = 0
    for root, _, names in os.walk('lib'):
        for f in names:
            p = os.path.join(root, f)
            if f.endswith('.dart') and not p.endswith('academy_error_text.dart'):
                n = process_whole(p)
                if n:
                    files += 1
                    total += n
    print(f'whole-error displays rewritten: {total}, files: {files}')
