"""Small Dart source scanner shared by the audit codemods (V6.207).

Finds the balanced extent of calls such as `Foo<T>(...)`, skipping string
literals (single, double, triple, raw, with `${...}` interpolation) and
comments, so brackets inside them never confuse the match.
"""
import re


def skip_string(src, i):
    """Index just after the string literal starting at src[i] (a quote or r)."""
    raw = False
    if src[i] == 'r':
        raw = True
        i += 1
    q = src[i]
    triple = src[i:i + 3] == q * 3
    end_token = q * 3 if triple else q
    i += 3 if triple else 1
    while i < len(src):
        if not raw and src[i] == '\\':
            i += 2
            continue
        if src.startswith(end_token, i):
            return i + len(end_token)
        if not raw and src.startswith('${', i):
            i = skip_code_until(src, i + 2, '}') + 1
            continue
        if not triple and src[i] == '\n':
            return i  # unterminated single-line string: stop at the line end
        i += 1
    return i


def skip_comment(src, i):
    if src.startswith('//', i):
        j = src.find('\n', i)
        return len(src) if j < 0 else j
    if src.startswith('/*', i):
        j = src.find('*/', i + 2)
        return len(src) if j < 0 else j + 2
    return i


def is_string_start(src, i):
    c = src[i]
    if c in '\'"':
        return True
    return c == 'r' and i + 1 < len(src) and src[i + 1] in '\'"' and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] == '_'))


def skip_code_until(src, i, closer):
    """Index of the `closer` that ends the code starting at i (depth 0)."""
    depth = 0
    while i < len(src):
        if src.startswith('//', i) or src.startswith('/*', i):
            i = skip_comment(src, i)
            continue
        if is_string_start(src, i):
            i = skip_string(src, i)
            continue
        c = src[i]
        if c in '([{':
            depth += 1
        elif c in ')]}':
            if depth == 0 and c == closer:
                return i
            depth -= 1
        i += 1
    return len(src)


def calls(src, name):
    """Yield (start, open_paren, end) for each `name(` / `name<...>(` call."""
    pattern = re.compile(r'(?<![\w.])' + name + r'(?:<[^>(;]*(?:<[^>(;]*>)?[^>(;]*>)?\(')
    for m in pattern.finditer(src):
        open_paren = m.end() - 1
        close = skip_code_until(src, open_paren + 1, ')')
        yield m.start(), open_paren, close + 1


def top_level_args(src, open_paren, end):
    """[(name or None, value_start, value_end)] of the call's arguments."""
    out, i, start = [], open_paren + 1, open_paren + 1
    while i < end - 1:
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
            out.append((start, i))
            start = i + 1
        i += 1
    if src[start:end - 1].strip():
        out.append((start, end - 1))
    result = []
    for a, b in out:
        text = src[a:b]
        m = re.match(r'\s*(\w+)\s*:(?!:)', text)
        if m:
            result.append((m.group(1), a + m.end(), b))
        else:
            result.append((None, a, b))
    return result
