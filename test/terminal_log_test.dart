import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/terminal_log.dart';

void main() {
  final at = DateTime.utc(2026, 11, 16, 8);

  test('a transcript is saved as joined lines with a UTC timestamp', () {
    final row =
        TerminalLog.create(id: 'l1', lines: ['> help', 'أوامر'], at: at);
    expect(row['text'], '> help\nأوامر');
    expect(row['at'], '2026-11-16T08:00:00.000Z');
  });

  test('an empty or blank transcript is refused', () {
    expect(() => TerminalLog.create(id: 'l1', lines: const [], at: at),
        throwsFormatException);
    expect(() => TerminalLog.create(id: 'l1', lines: ['  ', ' '], at: at),
        throwsFormatException);
  });

  test('a transcript over 20000 characters is refused', () {
    expect(
        () => TerminalLog.create(
            id: 'l1', lines: [List.filled(20001, 'a').join()], at: at),
        throwsFormatException);
  });

  test('only the newest 20 transcripts are kept and duplicates are refused',
      () {
    var rows = <Map<String, dynamic>>[];
    for (var i = 1; i <= 21; i++) {
      rows = TerminalLog.add(
          rows, TerminalLog.create(id: 'l$i', lines: ['x'], at: at));
    }
    expect(rows, hasLength(20));
    expect(rows.first['id'], 'l2');
    expect(
        () => TerminalLog.add(
            rows, TerminalLog.create(id: 'l21', lines: ['x'], at: at)),
        throwsFormatException);
  });
}
