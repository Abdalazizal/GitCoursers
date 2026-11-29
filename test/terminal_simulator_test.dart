import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/terminal_simulator.dart';

void main() {
  const titles = ['افتح الجهاز', 'اختبر الاتصال'];

  test('help lists only allowed teaching commands', () {
    final out =
        TerminalSimulator.run('help', stepTitles: titles, completedSteps: 0);
    expect(out, contains('steps'));
    expect(out, contains('لا ينفذ أوامر حقيقية'));
  });

  test('steps and status reflect the given lab state', () {
    expect(
        TerminalSimulator.run('steps', stepTitles: titles, completedSteps: 0),
        contains('2. اختبر الاتصال'));
    expect(
        TerminalSimulator.run('status', stepTitles: titles, completedSteps: 1),
        'أنجزت 1 من 2 خطوة.');
    expect(
        TerminalSimulator.run('status', stepTitles: titles, completedSteps: 9),
        'أنجزت 2 من 2 خطوة.');
  });

  test('unknown commands are refused and never executed', () {
    final out = TerminalSimulator.run('rm -rf /',
        stepTitles: titles, completedSteps: 0);
    expect(out, contains('غير مدعوم'));
    expect(out, isNot(contains('ran')));
  });

  test('oversized input is refused before parsing', () {
    final out = TerminalSimulator.run('help ${'x' * 300}',
        stepTitles: titles, completedSteps: 0);
    expect(out, contains('طويل'));
  });

  test('empty input prints nothing', () {
    expect(TerminalSimulator.run('   ', stepTitles: titles, completedSteps: 0),
        '');
  });

  TerminalSession session({List<String>? titles, int done = 0}) =>
      TerminalSession(
          stepTitles: titles ?? const ['افتح الجهاز', 'اختبر الاتصال'],
          completedSteps: () => done);

  test('ls lists the simulated files in their fixed order', () {
    expect(session().run('ls'), 'readme.txt  lab_notes.txt');
  });

  test('cat shows a simulated file, and reports a missing one by name', () {
    final s = session();
    expect(s.run('cat readme.txt'), 'هذا ملف تدريبي داخل المحاكي فقط.');
    expect(s.run('cat missing.txt'), 'الملف غير موجود في المحاكي: missing.txt');
    expect(s.run('cat'), 'الاستخدام: cat <اسم الملف>');
  });

  test('paths outside the simulator are refused: host files, parents, home',
      () {
    final s = session();
    for (final bad in [
      'cat /etc/passwd',
      'cat ../secret',
      'cat ~/.ssh/id_rsa',
      r'cat C:\x'
    ]) {
      expect(s.run(bad), 'لا وصول إلى ملفات المضيف من المحاكي.', reason: bad);
    }
  });

  test('a session allows 50 commands, then refuses the 51st', () {
    final s = session(done: 1);
    for (var i = 0; i < 50; i++) {
      s.run('status');
    }
    expect(s.commandsLeft, 0);
    expect(s.run('status'), contains('انتهت الجلسة بعد 50 أمرًا'));
  });

  test('empty input costs nothing from the budget', () {
    final s = session();
    expect(s.run('   '), '');
    expect(s.commandsLeft, 50);
  });

  test('output longer than 2000 characters is cut with a visible note', () {
    final long = session(titles: List.generate(300, (i) => 'عنوان'));
    final out = long.run('steps');
    expect(out, contains('اقتُطع الناتج عند 2000 حرفًا'));
    expect(out.length, lessThan(2100));
  });

  test('the session refuses unknown commands through the simulator, unchanged',
      () {
    expect(session().run('rm -rf /'), contains('غير مدعوم'));
  });
}
