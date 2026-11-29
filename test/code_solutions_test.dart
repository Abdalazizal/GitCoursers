import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/code_solutions.dart';

void main() {
  final at = DateTime.utc(2026, 11, 16, 8);
  Map<String, dynamic> make(String id,
          {String title = 'حل 1', String text = 'print(1)'}) =>
      CodeSolutions.create(
          id: id, title: title, language: 'python', text: text, at: at);

  test('a valid solution keeps its trimmed title and a UTC timestamp', () {
    final row = CodeSolutions.create(
        id: 'a',
        title: '  حل 1  ',
        language: 'dart',
        text: 'void main() {}',
        at: at);
    expect(row['title'], 'حل 1');
    expect(row['language'], 'dart');
    expect(row['at'], '2026-11-16T08:00:00.000Z');
  });

  test('empty or overlong titles are refused', () {
    expect(() => make('a', title: '   '), throwsFormatException);
    expect(() => make('a', title: List.filled(81, 'a').join()),
        throwsFormatException);
    expect(
        make('a', title: List.filled(80, 'a').join())['title'], hasLength(80));
  });

  test('unknown language, blank text and oversize text are refused', () {
    expect(
        () => CodeSolutions.create(
            id: 'a', title: 't', language: 'cobol', text: 'x', at: at),
        throwsFormatException);
    expect(() => make('a', text: '  \n '), throwsFormatException);
    expect(() => make('a', text: List.filled(50001, 'a').join()),
        throwsFormatException);
  });

  test('duplicate ids are refused and the input list is not mutated', () {
    final rows = [make('a')];
    expect(() => CodeSolutions.add(rows, make('a')), throwsFormatException);
    final next = CodeSolutions.add(rows, make('b'));
    expect(rows, hasLength(1));
    expect(next.map((r) => r['id']), ['a', 'b']);
  });

  test('only the newest 100 solutions are kept', () {
    var rows = <Map<String, dynamic>>[];
    for (var i = 0; i <= 100; i++) {
      rows = CodeSolutions.add(rows, make('r$i'));
    }
    expect(rows, hasLength(100));
    expect(rows.first['id'], 'r1');
    expect(rows.last['id'], 'r100');
  });

  test('newestFirst returns reversed copies and leaves the input alone', () {
    final rows = [make('a'), make('b')];
    final shown = CodeSolutions.newestFirst(rows);
    expect(shown.map((r) => r['id']), ['b', 'a']);
    shown.first['title'] = 'تغيّر';
    expect(rows.last['title'], 'حل 1');
  });

  test(
      'update keeps the title and id, changes the text, and bumps the revision',
      () {
    final rows = [make('a'), make('b')];
    final next = CodeSolutions.update(rows,
        id: 'a', language: 'dart', text: 'void main() {}', at: at);
    expect(next.first['text'], 'void main() {}');
    expect(next.first['language'], 'dart');
    expect(next.first['title'], 'حل 1');
    expect(next.first['revision'], 2);
    expect(next.last['id'], 'b');
    expect(rows.first['text'], 'print(1)');
  });

  test(
      'update refuses an unknown id and blank text, leaving the rows unchanged',
      () {
    final rows = [make('a')];
    expect(
        () => CodeSolutions.update(rows,
            id: 'zz', language: 'dart', text: 'x', at: at),
        throwsFormatException);
    expect(
        () => CodeSolutions.update(rows,
            id: 'a', language: 'dart', text: '  ', at: at),
        throwsFormatException);
    expect(rows.first['revision'], 1);
  });

  test('archive hides nothing from storage and never deletes the row', () {
    final rows = [make('a'), make('b')];
    final next = CodeSolutions.archive(rows, 'a');
    expect(next, hasLength(2));
    expect(next.first['archived'], true);
    expect(rows.first.containsKey('archived'), false);
    expect(() => CodeSolutions.archive(rows, 'zz'), throwsFormatException);
  });

  test('unarchive brings an archived solution back and keeps its text', () {
    final archived = CodeSolutions.archive([make('a')], 'a');
    final restored = CodeSolutions.unarchive(archived, 'a');
    expect(restored.first['archived'], false);
    expect(restored.first['text'], 'print(1)');
    expect(archived.first['archived'], true);
    expect(
        () => CodeSolutions.unarchive(archived, 'zz'), throwsFormatException);
  });

  test('permanent delete is allowed only for archived solutions', () {
    final rows = [make('a'), make('b')];
    expect(() => CodeSolutions.remove(rows, 'a'), throwsFormatException);
    final archived = CodeSolutions.archive(rows, 'a');
    final left = CodeSolutions.remove(archived, 'a');
    expect(left.map((r) => r['id']), ['b']);
    expect(archived, hasLength(2));
    expect(() => CodeSolutions.remove(archived, 'zz'), throwsFormatException);
  });

  test(
      'removeWithBackup keeps a copy with a timestamp and never mutates its inputs',
      () {
    final archived = CodeSolutions.archive([make('a'), make('b')], 'a');
    final out = CodeSolutions.removeWithBackup(archived, const [], 'a',
        at: DateTime.utc(2026, 11, 16, 9));
    expect(out.rows.map((r) => r['id']), ['b']);
    expect(out.backups, hasLength(1));
    expect(out.backups.single['id'], 'a');
    expect(out.backups.single['text'], 'print(1)');
    expect(out.backups.single['backedUpAt'], '2026-11-16T09:00:00.000Z');
    expect(archived, hasLength(2));
  });

  test('removeWithBackup refuses an active solution, so nothing is backed up',
      () {
    expect(
        () => CodeSolutions.removeWithBackup([make('a')], const [], 'a',
            at: DateTime.utc(2026)),
        throwsFormatException);
  });

  test('a backup restores as an active solution and leaves the backup list',
      () {
    final out = CodeSolutions.removeWithBackup(
        CodeSolutions.archive([make('a'), make('b')], 'a'), const [], 'a',
        at: DateTime.utc(2026, 11, 16, 9));
    final back = CodeSolutions.restoreBackup(out.rows, out.backups, 'a');
    expect(back.rows.map((r) => r['id']), ['b', 'a']);
    expect(back.rows.last['archived'], false);
    expect(back.rows.last.containsKey('backedUpAt'), false);
    expect(back.backups, isEmpty);
    expect(out.backups, hasLength(1));
  });

  test('a restore is refused when a solution with the same id exists', () {
    final rows = [make('a')];
    final backups = [
      {...make('a'), 'archived': true, 'backedUpAt': '2026-11-16T09:00:00.000Z'}
    ];
    expect(() => CodeSolutions.restoreBackup(rows, backups, 'a'),
        throwsFormatException);
    expect(() => CodeSolutions.restoreBackup(rows, const [], 'zz'),
        throwsFormatException);
  });

  test('backups are listed newest first', () {
    final list = CodeSolutions.backupsNewestFirst([
      {'id': 'x'},
      {'id': 'y'}
    ]);
    expect(list.map((r) => r['id']), ['y', 'x']);
  });

  test('the backup list is full at 50 and refuses a 51st permanent delete', () {
    var backups = <Map<String, dynamic>>[];
    for (var i = 0; i < 50; i++) {
      final row = CodeSolutions.archive([make('r$i')], 'r$i');
      backups = CodeSolutions.removeWithBackup(row, backups, 'r$i',
              at: DateTime.utc(2026))
          .backups;
    }
    expect(backups, hasLength(50));
    expect(backups.first['id'], 'r0');
    final extra = CodeSolutions.archive([make('x')], 'x');
    expect(
        () => CodeSolutions.removeWithBackup(extra, backups, 'x',
            at: DateTime.utc(2026)),
        throwsFormatException);
    expect(backups, hasLength(50));
  });
}
