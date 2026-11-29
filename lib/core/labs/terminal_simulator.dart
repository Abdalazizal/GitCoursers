/// Local, limited terminal simulator for section 05 (default decision: no
/// server execution). It only answers a fixed set of teaching commands and
/// never runs anything on the device or a remote host.
class TerminalSimulator {
  static const maxInputChars = 200;
  static const allowedCommands = <String>{'help', 'steps', 'status', 'clear'};

  /// Returns the text to display for one input line. Unknown or oversized
  /// input is refused with an explanation; nothing is executed.
  static String run(String input,
      {required List<String> stepTitles, required int completedSteps}) {
    final line = input.trim();
    if (line.isEmpty) return '';
    if (line.length > maxInputChars) {
      return 'الأمر طويل جداً. الحد الأقصى $maxInputChars حرفاً.';
    }
    final command = line.split(RegExp(r'\s+')).first.toLowerCase();
    if (!allowedCommands.contains(command)) {
      return 'أمر غير مدعوم في المحاكي التعليمي: $command. اكتب help لعرض الأوامر المتاحة.';
    }
    switch (command) {
      case 'help':
        return 'الأوامر المتاحة: ${allowedCommands.join('، ')}. هذا محاكٍ محلي ولا ينفذ أوامر حقيقية.';
      case 'steps':
        if (stepTitles.isEmpty) return 'لا توجد خطوات تدريب مسجلة.';
        return [
          for (var i = 0; i < stepTitles.length; i++)
            '${i + 1}. ${stepTitles[i]}'
        ].join('\n');
      case 'status':
        final total = stepTitles.length;
        final done = completedSteps.clamp(0, total);
        return 'أنجزت $done من $total خطوة.';
      case 'clear':
        // Empty output; the screen decides to clear its transcript.
        return '';
    }
    return '';
  }
}

/// A limited session on top of [TerminalSimulator]: a budget of commands, a list of
/// simulated files held only in this object, and a cap on output size. Paths that point
/// outside the simulator (host files, parent folders, home folder) are refused.
class TerminalSession {
  TerminalSession({required this.stepTitles, required this.completedSteps});

  static const int maxCommands = 50;
  static const int maxOutputChars = 2000;
  static const Map<String, String> virtualFiles = {
    'readme.txt': 'هذا ملف تدريبي داخل المحاكي فقط.',
    'lab_notes.txt': 'ابدأ بالأمر help ثم steps.',
  };

  final List<String> stepTitles;
  final int Function() completedSteps;
  int _used = 0;

  int get commandsLeft => (maxCommands - _used).clamp(0, maxCommands).toInt();

  /// Text to show for one input line. Empty input prints nothing and costs nothing.
  String run(String input) {
    final line = input.trim();
    if (line.isEmpty) return '';
    if (line.length > TerminalSimulator.maxInputChars) {
      return 'الأمر طويل جداً. الحد الأقصى ${TerminalSimulator.maxInputChars} حرفاً.';
    }
    if (_used >= maxCommands) {
      return 'انتهت الجلسة بعد $maxCommands أمرًا. أعد فتح المختبر لبدء جلسة جديدة.';
    }
    _used++;
    final out = _dispatch(line);
    if (out.length <= maxOutputChars) return out;
    return '${out.substring(0, maxOutputChars)}\n… (اقتُطع الناتج عند $maxOutputChars حرفًا)';
  }

  String _dispatch(String line) {
    final parts = line.split(RegExp(r'\s+'));
    switch (parts.first.toLowerCase()) {
      case 'help':
        return 'الأوامر المتاحة: help، steps، status، clear، ls، cat <اسم الملف>. '
            'هذا محاكٍ محلي ولا ينفذ أوامر حقيقية.';
      case 'ls':
        return virtualFiles.keys.join('  ');
      case 'cat':
        if (parts.length != 2) return 'الاستخدام: cat <اسم الملف>';
        final name = parts[1];
        if (name.contains('/') ||
            name.contains('\\') ||
            name.contains('..') ||
            name.startsWith('~')) {
          return 'لا وصول إلى ملفات المضيف من المحاكي.';
        }
        return virtualFiles[name] ?? 'الملف غير موجود في المحاكي: $name';
      default:
        return TerminalSimulator.run(line,
            stepTitles: stepTitles, completedSteps: completedSteps());
    }
  }
}
