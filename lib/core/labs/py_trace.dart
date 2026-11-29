/// محرّك تتبّع لمجموعة فرعية صغيرة من Python. لا يشغّل أي كود خارجي.
///
/// يدعم: الإسناد، و print(تعبير)، و pass، و if / elif / else، و while،
/// و for في range(n)، والتعبيرات بالأعداد الصحيحة والنصوص والقيم المنطقية
/// مع + - * // % والمقارنات.
/// لا يدعم: الدوال، والقوائم، والقواميس، والاستيراد، والكلاسات، والتعليقات في آخر السطر.
/// كل جملة منفّذة تُسجَّل مع لقطة للمتغيرات والمخرجات حتى تلك اللحظة.
class PyTraceStep {
  const PyTraceStep(
      {required this.line, required this.vars, required this.output});

  /// رقم السطر الذي نُفّذ أو قُيّم.
  final int line;

  /// لقطة للمتغيرات مرتبة بالاسم بعد التنفيذ.
  final Map<String, Object> vars;

  /// كل المخرجات المطبوعة حتى هذه الخطوة.
  final String output;
}

class PyTraceResult {
  const PyTraceResult(
      {required this.steps, required this.output, this.error, this.errorLine});

  final List<PyTraceStep> steps;
  final String output;
  final String? error;
  final int? errorLine;

  bool get ok => error == null;
}

class PyTrace {
  static const int defaultMaxSteps = 500;
  static const int maxCodeChars = 5000;

  /// Text shown for a value, with Python spelling for booleans.
  static String display(Object value) => _show(value);

  /// Arabic label for the type of a value.
  static String typeLabel(Object value) => _typeName(value);

  static PyTraceResult run(String code, {int maxSteps = defaultMaxSteps}) {
    if (code.length > maxCodeChars) {
      return const PyTraceResult(
        steps: [],
        output: '',
        error: 'الكود أطول من $maxCodeChars حرف',
      );
    }
    final runner = _Runner(maxSteps);
    try {
      final program = _Parser(code).parseProgram();
      runner.execBlock(program);
      return PyTraceResult(steps: runner.steps, output: runner.out.toString());
    } on _PyError catch (e) {
      return PyTraceResult(
        steps: runner.steps,
        output: runner.out.toString(),
        error: e.message,
        errorLine: e.line,
      );
    }
  }
}

class _PyError implements Exception {
  _PyError(this.line, this.message);

  final int line;
  final String message;
}

String _typeName(Object v) {
  if (v is int) return 'عدد صحيح';
  if (v is String) return 'نص';
  if (v is bool) return 'قيمة منطقية';
  return 'غير معروف';
}

bool _truthy(Object v, int line) {
  if (v is bool) return v;
  if (v is int) return v != 0;
  if (v is String) return v.isNotEmpty;
  throw _PyError(line, 'لا يمكن تقييم ${_typeName(v)} كشرط');
}

String _show(Object v) => v is bool ? (v ? 'True' : 'False') : v.toString();

int _floorDiv(int a, int b, int line) {
  if (b == 0) throw _PyError(line, 'القسمة على صفر');
  var q = a ~/ b;
  if (a % b != 0 && ((a < 0) != (b < 0))) q -= 1;
  return q;
}

(int, int) _ints(Object a, Object b, String op, int line) {
  if (a is int && b is int) return (a, b);
  throw _PyError(line,
      'العملية $op تحتاج عددين صحيحين، ووصلنا إلى ${_typeName(a)} و${_typeName(b)}');
}

int _cmp(Object a, Object b, int line) {
  if (a is int && b is int) return a.compareTo(b);
  if (a is String && b is String) return a.compareTo(b);
  throw _PyError(line, 'لا يمكن مقارنة ${_typeName(a)} مع ${_typeName(b)}');
}

Object _arith(String op, Object a, Object b, int line) {
  final (x, y) = _ints(a, b, op, line);
  switch (op) {
    case '-':
      return x - y;
    case '*':
      return x * y;
    case '//':
      return _floorDiv(x, y, line);
    default:
      return x - _floorDiv(x, y, line) * y;
  }
}

abstract class _Ex {
  Object eval(Map<String, Object> env);
}

class _Lit implements _Ex {
  _Lit(this.v);

  final Object v;

  @override
  Object eval(Map<String, Object> env) => v;
}

class _Ref implements _Ex {
  _Ref(this.line, this.name);

  final int line;
  final String name;

  @override
  Object eval(Map<String, Object> env) {
    final v = env[name];
    if (v == null) throw _PyError(line, 'الاسم "$name" غير معرّف');
    return v;
  }
}

class _Bin implements _Ex {
  _Bin(this.line, this.op, this.l, this.r);

  final int line;
  final String op;
  final _Ex l;
  final _Ex r;

  @override
  Object eval(Map<String, Object> env) {
    final a = l.eval(env);
    final b = r.eval(env);
    switch (op) {
      case '+':
        if (a is int && b is int) return a + b;
        if (a is String && b is String) return a + b;
        throw _PyError(line, 'لا يمكن جمع ${_typeName(a)} مع ${_typeName(b)}');
      case '-':
      case '*':
      case '//':
      case '%':
        return _arith(op, a, b, line);
      case '==':
        return a == b;
      case '!=':
        return a != b;
      case '<':
        return _cmp(a, b, line) < 0;
      case '>':
        return _cmp(a, b, line) > 0;
      case '<=':
        return _cmp(a, b, line) <= 0;
      case '>=':
        return _cmp(a, b, line) >= 0;
      default:
        throw _PyError(line, 'عامل غير معروف $op');
    }
  }
}

abstract class _St {
  _St(this.line);

  final int line;
}

class _Assign extends _St {
  _Assign(super.line, this.name, this.value);

  final String name;
  final _Ex value;
}

class _Print extends _St {
  _Print(super.line, this.value);

  final _Ex value;
}

class _Pass extends _St {
  _Pass(super.line);
}

class _Branch {
  _Branch(this.line, this.cond, this.body);

  final int line;
  final _Ex cond;
  final List<_St> body;
}

class _If extends _St {
  _If(super.line, this.branches, this.orElse);

  final List<_Branch> branches;
  final List<_St>? orElse;
}

class _While extends _St {
  _While(super.line, this.cond, this.body);

  final _Ex cond;
  final List<_St> body;
}

class _For extends _St {
  _For(super.line, this.name, this.count, this.body);

  final String name;
  final _Ex count;
  final List<_St> body;
}

class _Tok {
  const _Tok(this.kind, this.text);

  final String kind;
  final String text;
}

final RegExp _tokenRe = RegExp(
  r"""\s*(?:(\d+)|"([^"]*)"|'([^']*)'|([A-Za-z_][A-Za-z0-9_]*)|(//|==|!=|<=|>=|[-+*%<>()]))""",
);

List<_Tok> _lex(String src, int line) {
  final toks = <_Tok>[];
  var pos = 0;
  while (pos < src.length) {
    if (src.substring(pos).trim().isEmpty) break;
    final m = _tokenRe.matchAsPrefix(src, pos);
    if (m == null) {
      final ch = src.substring(pos).trimLeft()[0];
      if (ch == '[' || ch == '{') {
        throw _PyError(line, 'القوائم والقواميس غير مدعومة في هذا التتبّع');
      }
      throw _PyError(line, 'رمز غير مدعوم قرب "$ch"');
    }
    if (m.group(1) != null) {
      toks.add(_Tok('int', m.group(1)!));
    } else if (m.group(2) != null) {
      toks.add(_Tok('str', m.group(2)!));
    } else if (m.group(3) != null) {
      toks.add(_Tok('str', m.group(3)!));
    } else if (m.group(4) != null) {
      toks.add(_Tok('name', m.group(4)!));
    } else {
      toks.add(_Tok('op', m.group(5)!));
    }
    pos = m.end;
  }
  return toks;
}

class _ExParser {
  _ExParser(this._t, this._line);

  final List<_Tok> _t;
  final int _line;
  int _i = 0;

  bool get atEnd => _i >= _t.length;

  bool _isOp(Set<String> ops) =>
      !atEnd && _t[_i].kind == 'op' && ops.contains(_t[_i].text);

  _Ex parseCompare() {
    var left = parseAdd();
    while (_isOp({'==', '!=', '<', '>', '<=', '>='})) {
      final op = _t[_i++].text;
      left = _Bin(_line, op, left, parseAdd());
    }
    return left;
  }

  _Ex parseAdd() {
    var left = parseMul();
    while (_isOp({'+', '-'})) {
      final op = _t[_i++].text;
      left = _Bin(_line, op, left, parseMul());
    }
    return left;
  }

  _Ex parseMul() {
    var left = parseUnary();
    while (_isOp({'*', '//', '%'})) {
      final op = _t[_i++].text;
      left = _Bin(_line, op, left, parseUnary());
    }
    return left;
  }

  _Ex parseUnary() {
    if (_isOp({'-'})) {
      _i++;
      return _Bin(_line, '-', _Lit(0), parseUnary());
    }
    return parsePrimary();
  }

  _Ex parsePrimary() {
    if (atEnd) throw _PyError(_line, 'تعبير ناقص');
    final tok = _t[_i++];
    switch (tok.kind) {
      case 'int':
        final v = int.tryParse(tok.text);
        if (v == null) throw _PyError(_line, 'العدد كبير جدًا');
        return _Lit(v);
      case 'str':
        return _Lit(tok.text);
      case 'name':
        if (tok.text == 'True') return _Lit(true);
        if (tok.text == 'False') return _Lit(false);
        return _Ref(_line, tok.text);
      default:
        if (tok.text == '(') {
          final e = parseCompare();
          if (!_isOp({')'})) throw _PyError(_line, 'قوس غير مغلق');
          _i++;
          return e;
        }
        throw _PyError(_line, 'رمز غير متوقع "${tok.text}"');
    }
  }
}

_Ex _expr(String src, int line) {
  final p = _ExParser(_lex(src, line), line);
  final e = p.parseCompare();
  if (!p.atEnd) throw _PyError(line, 'تعبير غير مكتمل');
  return e;
}

/// Explains why a line is outside the supported subset.
String _unsupportedMessage(String t) {
  if (t.startsWith('def ')) return 'الدوال (def) غير مدعومة في هذا التتبّع';
  if (t.startsWith('class ')) {
    return 'الكلاسات (class) غير مدعومة في هذا التتبّع';
  }
  if (t.startsWith('import ') || t.startsWith('from ')) {
    return 'الاستيراد غير مدعوم في هذا التتبّع';
  }
  if (t.startsWith('return ') || t == 'return') {
    return 'الدوال غير مدعومة، فلا يوجد return';
  }
  return 'جملة غير مدعومة: $t';
}

class _Line {
  _Line(this.no, this.indent, this.text);

  final int no;
  final int indent;
  final String text;
}

class _Parser {
  _Parser(String code) {
    final raw = code.split('\n');
    for (var i = 0; i < raw.length; i++) {
      final s = raw[i].replaceFirst(RegExp(r'\r$'), '');
      final t = s.trimLeft();
      if (t.isEmpty || t.startsWith('#')) continue;
      final indent = s.length - t.length;
      if (s.substring(0, indent).contains('\t')) {
        throw _PyError(i + 1, 'استخدم مسافات بدل التابّ للمسافة البادئة');
      }
      _lines.add(_Line(i + 1, indent, t.trimRight()));
    }
  }

  final List<_Line> _lines = [];
  int _at = 0;

  List<_St> parseProgram() {
    final body = _block(0);
    if (_at < _lines.length) {
      throw _PyError(_lines[_at].no,
          'جملة غير متوقعة، تأكد من المسافة البادئة أو وجود if قبل elif');
    }
    return body;
  }

  List<_St> _block(int indent) {
    final out = <_St>[];
    while (_at < _lines.length && _lines[_at].indent >= indent) {
      final ln = _lines[_at];
      if (ln.indent > indent) throw _PyError(ln.no, 'مسافة بادئة غير متوقعة');
      if (ln.text.startsWith('elif ') || ln.text == 'else:') break;
      out.add(_statement());
    }
    return out;
  }

  List<_St> _body(int headerIndent, int headerNo) {
    if (_at >= _lines.length || _lines[_at].indent <= headerIndent) {
      throw _PyError(headerNo, 'متوقع سطر مُزاح بعد هذا السطر');
    }
    return _block(_lines[_at].indent);
  }

  _St _statement() {
    final ln = _lines[_at];
    final t = ln.text;
    final no = ln.no;
    _at++;

    if (t == 'pass') return _Pass(no);

    if (t.startsWith('print(') && t.endsWith(')')) {
      return _Print(no, _expr(t.substring(6, t.length - 1), no));
    }

    if (t.startsWith('if ') && t.endsWith(':')) {
      final branches = <_Branch>[
        _Branch(
            no, _expr(t.substring(3, t.length - 1), no), _body(ln.indent, no)),
      ];
      List<_St>? orElse;
      while (_at < _lines.length && _lines[_at].indent == ln.indent) {
        final nx = _lines[_at];
        if (nx.text.startsWith('elif ') && nx.text.endsWith(':')) {
          _at++;
          branches.add(_Branch(
            nx.no,
            _expr(nx.text.substring(5, nx.text.length - 1), nx.no),
            _body(nx.indent, nx.no),
          ));
        } else if (nx.text == 'else:') {
          _at++;
          orElse = _body(nx.indent, nx.no);
          break;
        } else {
          break;
        }
      }
      return _If(no, branches, orElse);
    }

    if (t.startsWith('while ') && t.endsWith(':')) {
      return _While(
          no, _expr(t.substring(6, t.length - 1), no), _body(ln.indent, no));
    }

    final forM = RegExp(r'^for ([A-Za-z_][A-Za-z0-9_]*) in range\((.+)\):$')
        .firstMatch(t);
    if (forM != null) {
      return _For(
          no, forM.group(1)!, _expr(forM.group(2)!, no), _body(ln.indent, no));
    }

    final assignM =
        RegExp(r'^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)\s*(.+)$').firstMatch(t);
    if (assignM != null) {
      return _Assign(no, assignM.group(1)!, _expr(assignM.group(2)!, no));
    }

    throw _PyError(no, _unsupportedMessage(t));
  }
}

class _Runner {
  _Runner(this.maxSteps);

  final int maxSteps;
  final Map<String, Object> env = {};
  final StringBuffer out = StringBuffer();
  final List<PyTraceStep> steps = [];

  void _record(int line) {
    if (steps.length >= maxSteps) {
      throw _PyError(
          line, 'تجاوز الحد الأقصى للخطوات ($maxSteps)، والتتبّع توقّف هنا');
    }
    final keys = env.keys.toList()..sort();
    steps.add(PyTraceStep(
      line: line,
      vars: {for (final k in keys) k: env[k]!},
      output: out.toString(),
    ));
  }

  void execBlock(List<_St> body) {
    for (final s in body) {
      _exec(s);
    }
  }

  void _exec(_St s) {
    if (s is _Assign) {
      env[s.name] = s.value.eval(env);
      _record(s.line);
      return;
    }
    if (s is _Print) {
      out.writeln(_show(s.value.eval(env)));
      _record(s.line);
      return;
    }
    if (s is _Pass) {
      _record(s.line);
      return;
    }
    if (s is _If) {
      for (final b in s.branches) {
        final c = b.cond.eval(env);
        _record(b.line);
        if (_truthy(c, b.line)) {
          execBlock(b.body);
          return;
        }
      }
      final orElse = s.orElse;
      if (orElse != null) execBlock(orElse);
      return;
    }
    if (s is _While) {
      while (true) {
        final c = s.cond.eval(env);
        _record(s.line);
        if (!_truthy(c, s.line)) return;
        execBlock(s.body);
      }
    }
    if (s is _For) {
      final n = s.count.eval(env);
      if (n is! int) throw _PyError(s.line, 'range يحتاج عددًا صحيحًا');
      for (var i = 0; i < n; i++) {
        env[s.name] = i;
        _record(s.line);
        execBlock(s.body);
      }
      return;
    }
    throw _PyError(s.line, 'جملة غير معروفة');
  }
}
