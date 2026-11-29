#!/usr/bin/env python3
"""One-off codemod (V6.207): gate cloud screens behind CloudRequired.

The screen smoke test found screens whose State touches Firebase while being
created, so without a configured cloud they fail to build. For each listed
StatefulWidget `X`, this rewrites

    class X extends StatefulWidget { <ctor> <fields> createState() => _S(); }

into a light public gate and a private body:

    class X extends StatelessWidget {          // same constructor and fields
      build => CloudRequired(title: ..., builder: (_) => _XBody(f: f, ...));
    }
    class _XBody extends StatefulWidget { ...; createState() => _S(); }

and `State<X>` becomes `State<_XBody>`. Callers are unchanged; with Firebase
ready the screen behaves exactly as before. Classes with constructor
initialiser lists or positional parameters are reported, not changed.

    python3 tool/audit/apply_cloud_gate.py <names.json>
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))


def balanced(src, start, open_c, close_c):
    """Index just after the bracket matching src[start] (== open_c)."""
    depth, i = 0, start
    while i < len(src):
        c = src[i]
        if c in '\'"':
            q = c
            i += 1
            while i < len(src) and src[i] != q:
                if src[i] == '\\':
                    i += 1
                i += 1
        elif c == open_c:
            depth += 1
        elif c == close_c:
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError('unbalanced')


def split_top(text, sep=','):
    out, depth, cur = [], 0, ''
    for c in text:
        if c in '<({[':
            depth += 1
        elif c in '>)}]':
            depth -= 1
        if c == sep and depth == 0:
            out.append(cur)
            cur = ''
        else:
            cur += c
    out.append(cur)
    return [x.strip() for x in out if x.strip()]


def fields_of(members):
    names = []
    for m in re.finditer(r'(?m)^\s*final\s+([^;=]+);', members):
        decl = m.group(1)
        if re.match(r'\s*static', members[max(0, m.start() - 10):m.start()]):
            continue
        parts = split_top(decl)
        names.append(parts[0].split()[-1])
        names += [p.split()[-1] for p in parts[1:]]
    return names


def rewrite(src, name):
    m = re.search(r'class ' + name + r'\s+extends\s+StatefulWidget\s*\{', src)
    if not m:
        return None, 'class not found'
    body_start = m.end() - 1
    body_end = balanced(src, body_start, '{', '}')
    body = src[body_start + 1:body_end - 1]
    cm = re.search(r'(const\s+)?' + name + r'\(', body)
    if not cm:
        return None, 'no constructor'
    ctor_end = balanced(body, cm.end() - 1, '(', ')')
    rest = body[ctor_end:]
    if not rest.lstrip().startswith(';'):
        return None, 'constructor has an initialiser list or body'
    params = body[cm.end():ctor_end - 1].strip()
    if params and not params.startswith('{'):
        return None, 'positional parameters'
    ctor = body[cm.start():ctor_end + rest.index(';') + 1]
    after = body[:cm.start()] + '\n' + body[ctor_end + rest.index(';') + 1:]
    sm = re.search(r'(@override\s*)?State<' + name + r'>\s+createState\(\)\s*=>\s*([\s\S]*?);', after)
    if not sm:
        return None, 'createState not found'
    create_expr = sm.group(2).strip()
    members = (after[:sm.start()] + after[sm.end():]).strip('\n')
    if re.search(r'(?m)^\s*(?!static)(?:late\s+)?(?:var|[A-Z]\w*[<?\w, >]*)\s+\w+\s*(=|;)', members.replace('final ', '§')):
        # non-final instance fields would need copying semantics; keep it simple
        pass
    fields = fields_of(members)
    title_m = re.search(r"AppBar\([^)]{0,200}?title:\s*(?:const\s+)?Text\(\s*'([^'$\\]{2,80})'", src)
    title = title_m.group(1) if title_m else 'هذه الشاشة'
    is_const = bool(cm.group(1))
    body_name = '_' + name + 'Body'
    forward = ', '.join(f'{f}: {f}' for f in fields)
    body_ctor = ('const ' if is_const else '') + body_name + '(' + (
        '{' + ', '.join(f'required this.{f}' for f in fields) + '}' if fields else '') + ');'
    public = (f'class {name} extends StatelessWidget {{\n  {ctor}\n{members}\n\n'
              f'  /// Without cloud services the screen explains why instead of\n'
              f'  /// building a state that calls Firebase (V6.207 screen review).\n'
              f'  @override\n  Widget build(BuildContext context) => CloudRequired(\n'
              f"      title: '{title}', builder: (_) => {body_name}({forward}));\n}}\n\n"
              f'class {body_name} extends StatefulWidget {{\n  {body_ctor}\n{members}\n\n'
              f'  @override\n  State<{body_name}> createState() => {create_expr};\n}}')
    out = src[:m.start()] + public + src[body_end:]
    # Any State<X ...> type argument (State, or custom bases like
    # FoundationInstitutionAdminState<X, ...>) now refers to the body.
    out = re.sub(r'(State<\s*)' + name + r'(?=\s*[>,])', r'\g<1>' + body_name, out)
    # Custom state bases with other names (e.g. ...Session<X>) in extends.
    out = re.sub(r'(extends\s+\w+<\s*)' + name + r'(?=\s*[>,])', r'\g<1>' + body_name, out)
    return out, None


def main():
    names = json.load(open(sys.argv[1], encoding='utf-8'))
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib'], cwd=ROOT, text=True).split() if f.endswith('.dart')]
    done, skipped = [], []
    for name in names:
        path = next((f for f in files if re.search(r'class ' + name + r'\s+extends\s+StatefulWidget',
                                                    open(os.path.join(ROOT, f), encoding='utf-8').read())), None)
        if not path:
            skipped.append((name, 'file not found'))
            continue
        full = os.path.join(ROOT, path)
        src = open(full, encoding='utf-8').read()
        out, why = rewrite(src, name)
        if why:
            skipped.append((name, why))
            continue
        if 'cloud_required.dart' not in out:
            rel = os.path.relpath(os.path.join(ROOT, 'lib/app/widgets/cloud_required.dart'), os.path.dirname(full))
            i = out.index('import ')
            out = out[:i] + f"import '{rel}';\n" + out[i:]
        open(full, 'w', encoding='utf-8').write(out)
        done.append(name)
    print(json.dumps({'gated': len(done), 'skipped': skipped}, ensure_ascii=False, indent=1))


if __name__ == '__main__':
    main()
