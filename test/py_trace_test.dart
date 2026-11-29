import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/py_trace.dart';

void main() {
  test(
      'assignments and print record one step per statement, with variable snapshots',
      () {
    final r = PyTrace.run('x = 2\ny = x * 3 + 1\nprint(y)');
    expect(r.ok, isTrue);
    expect(r.output, '7\n');
    expect(r.steps.map((s) => s.line).toList(), [1, 2, 3]);
    expect(r.steps[1].vars, {'x': 2, 'y': 7});
    expect(r.steps[2].output, '7\n');
  });

  test(
      'while loop records each condition check and body line (hand-computed: 13 steps)',
      () {
    const code =
        'n = 3\ntotal = 0\nwhile n > 0:\n    total = total + n\n    n = n - 1\nprint(total)';
    final r = PyTrace.run(code);
    expect(r.ok, isTrue);
    expect(r.output, '6\n');
    expect(r.steps.map((s) => s.line).toList(),
        [1, 2, 3, 4, 5, 3, 4, 5, 3, 4, 5, 3, 6]);
    expect(r.steps[9].vars, {'n': 1, 'total': 6});
    expect(r.steps[12].vars, {'n': 0, 'total': 6});
  });

  test(
      'if / elif / else records the tested headers and runs only the taken branch',
      () {
    const code =
        'x = 5\nif x > 10:\n    print("big")\nelif x > 3:\n    print("mid")\nelse:\n    print("small")';
    final r = PyTrace.run(code);
    expect(r.output, 'mid\n');
    expect(r.steps.map((s) => s.line).toList(), [1, 2, 4, 5]);
  });

  test('// and % use floor semantics as in Python', () {
    final r = PyTrace.run('print(-7 // 2)\nprint(-7 % 2)');
    expect(r.output, '-4\n1\n');
  });

  test('for over range sums 0 to 2 with 8 recorded steps', () {
    const code =
        'total = 0\nfor i in range(3):\n    total = total + i\nprint(total)';
    final r = PyTrace.run(code);
    expect(r.output, '3\n');
    expect(r.steps.length, 8);
  });

  test('strings concatenate and print without quotes', () {
    final r = PyTrace.run('s = "ab" + "cd"\nprint(s)');
    expect(r.output, 'abcd\n');
  });

  test('mixing int and string reports the error with its line and no output',
      () {
    final r = PyTrace.run('print(1 + "a")');
    expect(r.ok, isFalse);
    expect(r.error, contains('لا يمكن جمع'));
    expect(r.errorLine, 1);
    expect(r.output, '');
  });

  test('an undefined name reports its line', () {
    final r = PyTrace.run('x = 1\nprint(z)');
    expect(r.error, contains('"z"'));
    expect(r.errorLine, 2);
  });

  test('an unsupported statement such as import is refused with its line', () {
    final r = PyTrace.run('x = 1\nimport os');
    // Imports get a dedicated explanation; other statements a generic one.
    expect(r.error, 'الاستيراد غير مدعوم في هذا التتبّع');
    expect(r.errorLine, 2);
    final other = PyTrace.run('x = 1\nwith x: pass');
    expect(other.error, contains('جملة غير مدعومة'));
    expect(other.errorLine, 2);
  });

  test('division by zero is reported', () {
    final r = PyTrace.run('print(5 // 0)');
    expect(r.error, 'القسمة على صفر');
  });

  test('a stray indent is reported on its own line', () {
    final r = PyTrace.run('x = 1\n  y = 2');
    expect(r.errorLine, 2);
    expect(r.error, contains('مسافة بادئة'));
  });

  test('the step limit stops an endless loop; 5 steps then error on line 2',
      () {
    final r = PyTrace.run('while True:\n    pass', maxSteps: 5);
    expect(r.ok, isFalse);
    expect(r.steps.length, 5);
    expect(r.errorLine, 2);
    expect(r.error, contains('الحد الأقصى'));
  });

  test('booleans print as True and False', () {
    final r = PyTrace.run('print(1 < 2)\nprint(1 == 2)');
    expect(r.output, 'True\nFalse\n');
  });

  test('display and typeLabel describe values for the memory view', () {
    expect(PyTrace.display(true), 'True');
    expect(PyTrace.display(7), '7');
    expect(PyTrace.typeLabel('a'), 'نص');
    expect(PyTrace.typeLabel(3), 'عدد صحيح');
  });

  test(
      'functions, classes, imports, and lists are refused with a specific message',
      () {
    expect(PyTrace.run('def f():\n    pass').error, contains('الدوال (def)'));
    expect(PyTrace.run('class A:\n    pass').error, contains('الكلاسات'));
    expect(PyTrace.run('import os').error, contains('الاستيراد'));
    expect(PyTrace.run('from os import path').error, contains('الاستيراد'));
    expect(PyTrace.run('x = [1, 2]').error, contains('القوائم والقواميس'));
    expect(PyTrace.run('x = {}').error, contains('القوائم والقواميس'));
  });

  test('a program longer than 5000 characters is refused before any step runs',
      () {
    final long =
        List.filled(1000, 'x = 1').join('\n'); // 1000*5 + 999 = 5999 characters
    final r = PyTrace.run(long);
    expect(r.ok, isFalse);
    expect(r.steps, isEmpty);
    expect(long.length, 5999);
    expect(r.error, 'الكود أطول من 5000 حرف');
  });

  test('a program of exactly 5000 characters is accepted', () {
    final code = 'x = 1'.padRight(5000);
    expect(code.length, 5000);
    expect(PyTrace.run(code).ok, isTrue);
  });

  test(
      'the default limit is 500 steps: the 501st recorded step is the loop test on line 1',
      () {
    final r = PyTrace.run('while True:\n    pass');
    expect(r.steps.length, 500);
    expect(r.errorLine, 1);
    expect(r.error, contains('500'));
  });
}
