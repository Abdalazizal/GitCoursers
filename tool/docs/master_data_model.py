"""Firestore data model for tool/docs/build_master_prompt.py.

Reads firestore.rules (every match path and its allow lines) and the backend
code (every write and query on a collection) and returns, per rule path:
who may read or write it, and the fields that the rules check, the server
writes, and the server queries. The field lists are extracted from the code
with a light parser; a field the code builds in a helper and passes along by
name cannot be seen, so the lists are a floor, not the full shape.
"""
import collections
import os
import re

IDENT = r'[A-Za-z_$][\w$]*'


# ----------------------------------------------------------------- rules
def parse_rules(text):
    """Returns [{path, allows:[(ops, cond)], comment}] for every match block."""
    out = []
    stack = []      # frames: path string or None for other braces
    comment = []
    token = re.compile(
        r'//([^\n]*)'
        r'|match\s+(/\S+)\s*\{'
        r'|allow\s+([a-z, ]+?)\s*:\s*if\s+(.*?);'
        r'|(\{)|(\})', re.S)
    pending_comment = []
    for m in token.finditer(text):
        if m.group(1) is not None:
            pending_comment.append(m.group(1).strip())
            continue
        if m.group(2):
            parent = next((f for f in reversed(stack) if isinstance(f, dict)), None)
            full = (parent['path'] if parent else '') + m.group(2)
            frame = {'path': full, 'allows': [], 'comment': ' '.join(pending_comment)}
            stack.append(frame)
            if '/databases/' not in m.group(2):
                out.append(frame)
            pending_comment = []
            continue
        if m.group(3):
            frame = next((f for f in reversed(stack) if isinstance(f, dict)), None)
            if frame is not None:
                ops = [o.strip() for o in m.group(3).split(',')]
                frame['allows'].append((ops, ' '.join(m.group(4).split())))
            pending_comment = []
            continue
        if m.group(5):
            stack.append(None)
            continue
        if m.group(6) and stack:
            stack.pop()
            pending_comment = []
    for f in out:
        f['path'] = f['path'].replace('/databases/{database}/documents', '')
    return out


ROLE_AR = {'student': 'طالب', 'teacher': 'معلم', 'admin': 'مدير'}
OP_AR = {'read': 'قراءة', 'get': 'قراءة مستند', 'list': 'سرد', 'write': 'كتابة',
         'create': 'إنشاء', 'update': 'تعديل', 'delete': 'حذف'}


def describe_condition(cond):
    if cond.strip() == 'false':
        return 'لا أحد من التطبيق'
    parts = []
    if 'request.auth.uid == userId' in cond or 'owner()' in cond:
        parts.append('صاحب الحساب نفسه')
    if 'email_verified' in cond or 'isVerifiedMember()' in cond or 'member()' in cond:
        parts.append('ببريد موثّق')
    if 'token.institutionId == institutionId' in cond or 'isVerifiedMember()' in cond or 'member()' in cond:
        parts.append('وعضو في المؤسسة نفسها')
    roles = re.findall(r"role\s*==\s*'(\w+)'", cond)
    for group in re.findall(r"role in \[([^\]]*)\]", cond):
        roles += re.findall(r"'(\w+)'", group)
    if 'canManage()' in cond:
        roles += ['teacher', 'admin']
    if roles:
        parts.append('بدور ' + ' أو '.join(dict.fromkeys(ROLE_AR.get(r, r) for r in roles)))
    if 'hasOnly' in cond or 'wellFormed' in cond:
        parts.append('وبالحقول المسموحة فقط')
    if 'lessonIsPublished' in cond or 'lessonGateAllows' in cond:
        parts.append('والدرس منشور وبوابته مفتوحة')
    if re.search(r"Id\s*==\s*'|backupId ==", cond):
        parts.append('وبمعرّف مستند محدد')
    if not parts:
        parts.append('مستخدم مسجّل' if 'request.auth != null' in cond else 'شرط خاص (انظر القاعدة)')
    return ' '.join(parts)


def describe_access(allows):
    if not allows:
        return 'لا قاعدة صريحة: مغلق افتراضيًا، والخادم وحده يصل'
    if all(c.strip() == 'false' for _, c in allows):
        return 'الخادم وحده (Admin SDK عبر الدوال): لا قراءة ولا كتابة من التطبيق'
    out = []
    for ops, cond in allows:
        out.append('، '.join(OP_AR.get(o, o) for o in ops) + ': ' + describe_condition(cond))
    return '؛ '.join(out)


def rule_fields(allows):
    fields = []
    for _, cond in allows:
        for group in re.findall(r'hasOnly\(\[([^\]]*)\]\)|hasAll\(\[([^\]]*)\]\)', cond):
            for g in group:
                fields += re.findall(r"'(\w+)'", g)
        fields += re.findall(r'request\.resource\.data\.(\w+)', cond)
        fields += re.findall(r'(?<!request\.)resource\.data\.(\w+)', cond)
    return list(dict.fromkeys(f for f in fields if f not in ('keys', 'get', 'size')))


# --------------------------------------------------------- JS scanning helpers
def _skip_string(src, i):
    q = src[i]
    i += 1
    while i < len(src):
        if src[i] == '\\':
            i += 2
            continue
        if src[i] == q:
            return i + 1
        i += 1
    return i


def _match_close(src, i):
    """src[i] is an opening bracket; returns the index after its partner."""
    depth = 0
    while i < len(src):
        ch = src[i]
        if ch in '\'"`':
            i = _skip_string(src, i)
            continue
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return i


def _split_top(src):
    """Splits a bracket's inner text on top-level commas."""
    parts, depth, start, i = [], 0, 0, 0
    while i < len(src):
        ch = src[i]
        if ch in '\'"`':
            i = _skip_string(src, i)
            continue
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        elif ch == ',' and depth == 0:
            parts.append(src[start:i])
            start = i + 1
        i += 1
    parts.append(src[start:])
    return [p.strip() for p in parts if p.strip()]


def object_keys(literal):
    keys = []
    for part in _split_top(literal[1:-1]):
        if part.startswith('...'):
            expr = re.sub(r'\s+', '', part[3:])
            if '?' in expr and '{' in expr:
                i = 0
                while True:
                    i = expr.find('{', i)
                    if i < 0:
                        break
                    j = _match_close(expr, i)
                    keys += ['?' + x for x in object_keys(expr[i:j]) if not x.startswith(('…', '?'))]
                    i = j
                continue
            call = re.fullmatch(r'((?:[\w$]+\.)*[\w$]+)\(.*\)', expr)
            keys.append('…' + (call.group(1) + '()' if call else expr[:40]))
            continue
        m = re.match(r"^(?:(" + IDENT + r")|'([\w.$-]+)'|\"([\w.$-]+)\")\s*:", part)
        if m:
            keys.append(m.group(1) or m.group(2) or m.group(3))
            continue
        if re.fullmatch(IDENT, part):
            keys.append(part)
    return keys


def _receiver(src, end):
    """The call chain that ends right before src[end] (backwards scan)."""
    i = end
    while i > 0:
        ch = src[i - 1]
        if ch in ')]':
            depth, j = 0, i - 1
            while j >= 0:
                if src[j] in ')]':
                    depth += 1
                elif src[j] in '([':
                    depth -= 1
                    if depth == 0:
                        break
                j -= 1
            i = j
            continue
        if re.match(r'[\w$.]', ch):
            i -= 1
            continue
        if ch == '?' and i < len(src) and src[i] == '.':
            i -= 1
            continue
        break
    return src[i:end]


COLL_LIT = re.compile(r"\bcollection(?:Group)?\(\s*['\"]([\w-]+)['\"]\s*\)")
GENERIC = {'history', 'audit', 'items', 'revisions', 'events', 'entries', 'members',
           'versions', 'records', 'comments', 'receipts', 'runs', 'jobs', 'steps'}
KEYWORDS = {'const', 'let', 'var', 'return', 'case', 'default', 'await', 'new', 'typeof',
            'async', 'function', 'if', 'else', 'for', 'while', 'this', 'tx', 'db', 'tx'}


def chain_tokens(expr):
    """Top-level identifiers and collection('x') literals of a call chain."""
    out, i = [], 0
    while i < len(expr):
        m = re.match(r"collection(?:Group)?\(\s*['\"]([\w-]+)['\"]\s*\)", expr[i:])
        if m:
            out.append(('lit', m.group(1)))
            i += m.end()
            continue
        ch = expr[i]
        if ch in '\'"`':
            i = _skip_string(expr, i)
            continue
        if ch in '([{':
            i = _match_close(expr, i)
            continue
        m = re.match(IDENT, expr[i:])
        if m:
            out.append(('id', m.group(0)))
            i += m.end()
            continue
        i += 1
    return out


def _rhs(src, at):
    rhs = src[at:at + 600]
    depth = 0
    for k, ch in enumerate(rhs):
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
            if depth < 0:
                return rhs[:k]
        elif ch in ',;\n' and depth == 0:
            return rhs[:k]
    return rhs


ASSIGN = re.compile(r'(?<![\w$.])(' + IDENT + r')\s*(?:=(?![=>])|:(?!:))\s*')


class FileModel:
    def __init__(self, path, src):
        self.path = path
        self.src = src
        self.bindings = collections.defaultdict(list)   # name -> [(pos, key)]
        self.objects = collections.defaultdict(list)    # name -> [(pos, rhs)]
        self.glob = {}
        for _ in range(2):
            self.bindings.clear()
            for m in ASSIGN.finditer(src):
                name = m.group(1)
                if name in KEYWORDS:
                    continue
                rhs = _rhs(src, m.end())
                if rhs.lstrip('(').startswith('{') or re.match(r'(?:await\s+)?[\w$.]+\(', rhs):
                    self.objects[name].append((m.start(), rhs))
                ids = {v for k, v in chain_tokens(rhs) if k == 'id'}
                if ids & {'await', 'get', 'data', 'exists', 'docs', 'size', 'id'}:
                    continue
                key = self.resolve(rhs, m.start())
                if key:
                    self.bindings[name].append((m.start(), key))

    def lookup(self, name, pos):
        rows = self.bindings.get(name)
        if rows:
            before = [k for p, k in rows if p < pos]
            if before:
                return before[-1]
            if len({k for _, k in rows}) == 1:
                return rows[0][1]
        return self.glob.get(name)

    def resolve(self, expr, pos):
        toks = chain_tokens(expr)
        leaf = None
        for idx in range(len(toks) - 1, -1, -1):
            kind, val = toks[idx]
            key = val if kind == 'lit' else (None if val in KEYWORDS else self.lookup(val, pos))
            if not key:
                continue
            if leaf is None:
                leaf = key
                if '/' in key or key.split('/')[-1] not in GENERIC:
                    return key
                continue
            return key.split('/')[-1] + '/' + leaf
        return leaf

    def object_text(self, name, pos):
        rows = [r for p, r in self.objects.get(name, []) if p < pos]
        return rows[-1] if rows else None


def _builders_of(fm):
    """function name -> object literal it returns, for one file."""
    index = {}
    pat = re.compile(r'function\s+(' + IDENT + r')\s*\(|(?<![\w$.])(' + IDENT + r')\s*=\s*(?:async\s*)?'
                     r'(?:\(([^()]*)\)|' + IDENT + r')\s*=>\s*')
    src = fm.src
    for m in pat.finditer(src):
        name = m.group(1) or m.group(2)
        if name in index:
            continue
        if m.group(1):
            k = _match_close(src, m.end() - 1)
            while k < len(src) and src[k] in ' \t\n':
                k += 1
            if k >= len(src) or src[k] != '{':
                continue
            body = src[k:_match_close(src, k)]
        else:
            k = m.end()
            if src.startswith('(', k) and re.match(r'\(\s*\{', src[k:]):
                at = src.index('{', k)
                index[name] = src[at:_match_close(src, at)]
                continue
            if not src.startswith('{', k):
                continue
            body = src[k:_match_close(src, k)]
        r = re.search(r'return\s*\(?\s*\{', body)
        if not r:
            continue
        at = r.end() - 1
        index[name] = body[at:_match_close(body, at)]
    return index


def _builder_index(models):
    per_file = {fm.path: _builders_of(fm) for fm in models}
    seen = collections.defaultdict(list)
    for rows in per_file.values():
        for name, body in rows.items():
            seen[name].append(body)
    shared = {n: b[0] for n, b in seen.items() if len(b) == 1}
    return per_file, shared


def _data_keys(fm, data, pos, builders, depth=0):
    data = data.strip()
    if depth > 2:
        return []
    if data.startswith('{'):
        keys = []
        for k in object_keys(data):
            if k.startswith('…'):
                inner = k[1:]
                expanded = _data_keys(fm, inner, pos, builders, depth + 1) if re.fullmatch(r'[\w$.]+(?:\(.*\))?', inner) else []
                keys += expanded or [k]
            elif k.startswith('?'):
                keys.append(k)
            else:
                keys.append(k)
        return keys
    m = re.fullmatch(r'(?:await\s+)?(?:[\w$]+\.)*(' + IDENT + r')\(.*\)', data, re.S)
    if m:
        local, shared = builders[0].get(fm.path, {}), builders[1]
        body = local.get(m.group(1)) or shared.get(m.group(1))
        if body:
            return _data_keys(fm, body, pos, builders, depth + 1)
    if re.fullmatch(IDENT, data):
        rhs = fm.object_text(data, pos)
        if rhs:
            return _data_keys(fm, rhs.lstrip('(').strip(), pos, builders, depth + 1) if rhs.lstrip('(').startswith('{') \
                else _data_keys(fm, rhs, pos, builders, depth + 1)
    return []


def scan_backend(root):
    """Returns key -> {'writes': {field: count}, 'queries': set, 'files': set}."""
    model = collections.defaultdict(lambda: {'writes': collections.Counter(),
                                             'queries': set(), 'files': set()})
    base = os.path.join(root, 'backend', 'functions')
    files = []
    for dirpath, _, names in os.walk(base):
        if 'node_modules' in dirpath:
            continue
        for n in names:
            if n.endswith('.cjs') and not n.endswith('.test.cjs'):
                files.append(os.path.join(dirpath, n))
    models = [FileModel(os.path.relpath(f, base), open(f, encoding='utf-8').read()) for f in sorted(files)]
    glob = collections.defaultdict(set)
    for fm in models:
        for name, rows in fm.bindings.items():
            glob[name].update(k for _, k in rows)
    unique = {n: next(iter(k)) for n, k in glob.items() if len(k) == 1 and len(n) > 2}
    builders = _builder_index(models)
    for fm in models:
        fm.glob = unique
        src = fm.src
        for key in set(COLL_LIT.findall(src)):
            model[key]['files'].add(fm.path)
        for m in re.finditer(r'\.(set|create|update|add)\(', src):
            open_at = m.end() - 1
            close = _match_close(src, open_at)
            args = _split_top(src[open_at + 1:close - 1])
            if not args:
                continue
            receiver = _receiver(src, m.start())
            rkey = fm.resolve(receiver, m.start())
            if rkey:
                ref, data = receiver, args[0]
            elif len(args) >= 2:
                ref, data = args[0], args[1]
            else:
                continue
            key = fm.resolve(ref, m.start())
            if not key:
                continue
            model[key]['files'].add(fm.path)
            for k in _data_keys(fm, data, m.start(), builders):
                model[key]['writes'][k] += 1
        for m in re.finditer(r"\.(where|orderBy)\(\s*['\"]([\w.]+)['\"]", src):
            key = fm.resolve(_receiver(src, m.start()), m.start())
            if key and m.group(2) != '__name__':
                model[key]['queries'].add(m.group(2))
    return model


def scan_dart(root, lib_files, read):
    """collection name -> Dart files that touch it directly."""
    out = collections.defaultdict(set)
    for f in lib_files:
        for name in COLL_LIT.findall(read(f)):
            out[name].add(f)
    return out


def literal_segments(path):
    """Collection names along a path (every even segment that is not a wildcard)."""
    parts = [p for p in path.strip('/').split('/') if p]
    return [p for i, p in enumerate(parts) if i % 2 == 0 and not p.startswith('{')]


def build(root, read, lib_files):
    rules = parse_rules(read('firestore.rules'))
    backend = scan_backend(root)
    dart = scan_dart(root, lib_files, read)
    last_count = collections.Counter(literal_segments(r['path'])[-1] for r in rules
                                     if literal_segments(r['path']))
    rows = []
    for r in rules:
        segs = literal_segments(r['path'])
        if not segs:
            continue
        name = segs[-1]
        keys = []
        if len(segs) >= 2 and segs[-2] not in ('institutions', 'users'):
            keys.append(segs[-2] + '/' + name)
        if name not in GENERIC or last_count[name] == 1:
            keys.append(name)
        if r['path'].startswith('/users/{userId}/{source}'):
            keys = ['verified_tasks', 'verified_assessments', 'verified_enrollments']
            name = 'verified_tasks | verified_assessments | verified_enrollments'
        writes = collections.Counter()
        queries, files = set(), set()
        for k in keys:
            b = backend.get(k)
            if b:
                writes.update(b['writes'])
                queries |= b['queries']
                files |= b['files']
        dart_files = set()
        for k in keys:
            dart_files |= dart.get(k.split('/')[-1], set())
        rows.append({
            'path': r['path'], 'name': name, 'comment': r['comment'],
            'access': describe_access(r['allows']),
            'client': any(c.strip() != 'false' for _, c in r['allows']),
            'rule_fields': rule_fields(r['allows']),
            'write_fields': [k for k, _ in sorted(writes.items(), key=lambda kv: (-kv[1], kv[0]))],
            'query_fields': sorted(queries),
            'modules': sorted(files),
            'dart': sorted(dart_files),
        })
    covered = set()
    for row in rows:
        covered.add(row['name'].split(' | ')[0])
        covered.update(row['name'].split(' | '))
    rule_names = {literal_segments(r['path'])[-1] for r in rules if literal_segments(r['path'])}
    server_only = []
    for key, b in sorted(backend.items()):
        leaf = key.split('/')[-1]
        if leaf in rule_names or leaf in covered:
            continue
        server_only.append({
            'name': key, 'write_fields': [k for k, _ in sorted(b['writes'].items(), key=lambda kv: (-kv[1], kv[0]))],
            'query_fields': sorted(b['queries']), 'modules': sorted(b['files']),
            'dart': sorted(dart.get(leaf, set())),
        })
    return rows, server_only
