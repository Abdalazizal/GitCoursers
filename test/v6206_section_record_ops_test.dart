import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_record_ops.dart';
import 'package:smart_horizons_academy/core/catalog/section_records.dart';

/// Axis 3 (unified section control) for the generic section records.
void main() {
  final t0 = DateTime.utc(2026, 11, 29, 8);
  final t1 = DateTime.utc(2026, 11, 29, 9);
  Map<String, dynamic> rec(String id, String title,
          {String status = 'new',
          int priority = 2,
          String tags = '',
          String updated = '2026-11-01'}) =>
      {
        'id': id,
        'title': title,
        'body': 'نص $title',
        'extra': '',
        'tags': tags,
        'status': status,
        'priority': priority,
        'createdAt': '2026-10-01',
        'updatedAt': updated,
      };
  List<Map<String, dynamic>> sample() => [
        rec('a', 'الجبر',
            status: 'active',
            priority: 1,
            tags: 'رياضيات، أساسي',
            updated: '2026-11-03'),
        rec('b', 'الهندسة',
            status: 'done', tags: 'رياضيات', updated: '2026-11-02'),
        rec('c', 'الكيمياء', priority: 3, tags: 'علوم', updated: '2026-11-01'),
      ];

  group('trash and permanent deletion', () {
    test('trash, restore and purge only from the trash', () {
      final input = sample();
      final trashed = SectionRecordOps.trash(input, {'b'}, t0);
      expect(input[1].containsKey('deletedAt'), isFalse,
          reason: 'input not mutated');
      expect(SectionRecordOps.viewOf(trashed[1]), 'trash');
      // Trashed records vanish from the normal views and legacy filter.
      expect(SectionRecords.filtered(trashed).map((r) => r['id']), ['a', 'c']);
      expect(
          () => SectionRecordOps.purge(trashed, {'a'}), throwsFormatException,
          reason: 'a live record is never purged');
      final restored = SectionRecordOps.restoreFromTrash(trashed, {'b'}, t1);
      expect(SectionRecordOps.isLive(restored[1]), isTrue);
      final purged = SectionRecordOps.purge(trashed, {'b'});
      expect(purged.map((r) => r['id']), ['a', 'c']);
      expect(SectionRecordOps.emptyTrash(trashed).length, 2);
    });

    test('operations on vanished ids are refused, not silently ignored', () {
      expect(() => SectionRecordOps.trash(sample(), {'zz'}, t0),
          throwsFormatException);
    });
  });

  group('bulk operations', () {
    test('status, priority, pin, archive and tags apply to the selection only',
        () {
      var rows = SectionRecordOps.setStatus(sample(), {'a', 'c'}, 'done', t0);
      expect(rows.map((r) => r['status']), ['done', 'done', 'done']);
      rows = SectionRecordOps.setPriority(rows, {'c'}, 1, t0);
      expect(rows[2]['priority'], 1);
      rows = SectionRecordOps.setPinned(rows, {'c'}, true);
      rows = SectionRecordOps.setArchived(rows, {'b'}, true, t0);
      expect(SectionRecordOps.viewOf(rows[1]), 'archived');
      rows = SectionRecordOps.addTags(rows, {'a', 'c'}, 'مراجعة, رياضيات', t0);
      expect(SectionRecordOps.tagsOf(rows[0]), ['رياضيات', 'أساسي', 'مراجعة']);
      expect(SectionRecordOps.tagsOf(rows[2]), ['علوم', 'مراجعة', 'رياضيات']);
      expect(() => SectionRecordOps.setStatus(rows, {'a'}, 'bogus', t0),
          throwsFormatException);
    });

    test('tag counts cover live records only', () {
      final rows = SectionRecordOps.trash(sample(), {'b'}, t0);
      expect(SectionRecordOps.tagCounts(rows).map((e) => '${e.key}:${e.value}'),
          ['أساسي:1', 'رياضيات:1', 'علوم:1']);
    });
  });

  group('history', () {
    test('editing keeps a bounded version history that can be restored', () {
      var rows = sample();
      for (var i = 0; i < 12; i++) {
        rows =
            SectionRecordOps.upsert(rows, {'id': 'a', 'title': 'الجبر $i'}, t0);
      }
      final history = SectionRecordOps.historyOf(rows[0]);
      expect(history.length, SectionRecordOps.maxHistory);
      expect(history.first['title'], 'الجبر 10');
      rows = SectionRecordOps.restoreVersion(rows, 'a', 0, t1);
      expect(rows[0]['title'], 'الجبر 10');
      // Restoring is itself reversible: the replaced content is in history.
      expect(SectionRecordOps.historyOf(rows[0]).first['title'], 'الجبر 11');
      expect(rows[0]['createdAt'], '2026-10-01', reason: 'createdAt preserved');
    });

    test('an unchanged save does not add history', () {
      final rows =
          SectionRecordOps.upsert(sample(), {'id': 'a', 'title': 'الجبر'}, t0);
      expect(SectionRecordOps.historyOf(rows[0]), isEmpty);
    });

    test('a record needs a title', () {
      expect(
          () =>
              SectionRecordOps.upsert(sample(), {'id': 'n', 'title': '  '}, t0),
          throwsFormatException);
    });
  });

  group('duplicate and order', () {
    test('duplicate is a fresh live copy placed after the original', () {
      var rows = SectionRecordOps.setPinned(sample(), {'a'}, true);
      rows = SectionRecordOps.upsert(rows, {'id': 'a', 'title': 'جبر'}, t0);
      rows = SectionRecordOps.duplicate(rows, 'a', 'a2', t1);
      expect(rows.map((r) => r['id']), ['a', 'a2', 'b', 'c']);
      expect(rows[1]['title'], 'نسخة من جبر');
      expect(rows[1]['pinned'], false);
      expect(rows[1].containsKey('history'), isFalse);
      expect(() => SectionRecordOps.duplicate(rows, 'a', 'b', t1),
          throwsFormatException);
    });

    test('manual order moves within bounds', () {
      expect(SectionRecordOps.moveBy(sample(), 'c', -1).map((r) => r['id']),
          ['a', 'c', 'b']);
      expect(SectionRecordOps.moveBy(sample(), 'a', -1).map((r) => r['id']),
          ['a', 'b', 'c']);
    });
  });

  group('query', () {
    test('pinned first, then multi-key sort; filters combine', () {
      var rows = SectionRecordOps.setPinned(sample(), {'c'}, true);
      final byPriority = SectionRecordOps.query(
          rows,
          const SectionQuery(
              sort: [SectionSort('priority'), SectionSort('title')]));
      expect(byPriority.map((r) => r['id']), ['c', 'a', 'b']);
      final maths =
          SectionRecordOps.query(rows, const SectionQuery(tags: ['رياضيات']));
      expect(maths.map((r) => r['id']).toSet(), {'a', 'b'});
      final done =
          SectionRecordOps.query(rows, const SectionQuery(statuses: {'done'}));
      expect(done.map((r) => r['id']), ['b']);
      // Arabic-insensitive search: taa marbuta and alef forms.
      final search =
          SectionRecordOps.query(rows, const SectionQuery(text: 'الهندسه'));
      expect(search.map((r) => r['id']), ['b']);
      rows = SectionRecordOps.trash(rows, {'a'}, t0);
      expect(
          SectionRecordOps.query(rows, const SectionQuery(view: 'trash'))
              .map((r) => r['id']),
          ['a']);
    });

    test('saved filters round-trip and reject unknown values', () {
      const q = SectionQuery(
          view: 'archived',
          text: 'جبر',
          statuses: {'done', 'new'},
          tags: ['رياضيات'],
          priority: 1,
          sort: [SectionSort('title', descending: true)]);
      final back = SectionQuery.fromJson(jsonDecode(jsonEncode(q.toJson())));
      expect(back.toJson(), q.toJson());
      final bad = SectionQuery.fromJson({
        'view': 'x',
        'statuses': ['zz'],
        'priority': 9,
        'sort': [
          {'key': 'nope'}
        ]
      });
      expect(bad.view, 'active');
      expect(bad.statuses, isEmpty);
      expect(bad.priority, isNull);
      expect(bad.sort.single.key, 'updated');
    });
  });

  group('CSV and import', () {
    test('CSV round-trips Arabic, commas, quotes and line breaks', () {
      final rows = [
        rec('q', 'عنوان، مع "اقتباس"', tags: 'أ, ب')
          ..['body'] = 'سطر أول\nسطر ثان'
      ];
      final csv = SectionRecordOps.toCsv(rows);
      expect(csv.startsWith('﻿'), isTrue, reason: 'BOM for Excel');
      final table = SectionRecordOps.parseCsv(csv);
      expect(table.first, SectionRecordOps.csvColumns);
      expect(table[1][1], 'عنوان، مع "اقتباس"');
      expect(table[1][2], 'سطر أول\nسطر ثان');
    });

    test('formula-like cells are neutralised (CSV injection)', () {
      final csv =
          SectionRecordOps.toCsv([rec('x', '=HYPERLINK("http://bad")')]);
      expect(csv, contains("'=HYPERLINK"));
    });

    test('import updates by id, adds new rows and reports skipped rows', () {
      const csv = 'id,title,status,priority,tags\r\n'
          'a,الجبر المحدث,done,1,رياضيات\r\n'
          ',سجل جديد,active,3,\r\n'
          ',,new,2,\r\n'
          'a,مكرر,new,2,\r\n';
      final result =
          SectionRecordOps.import(sample(), csv, t1, newId: (i) => 'imp$i');
      expect(result.added, 1);
      expect(result.updated, 1);
      expect(result.skipped.length, 2);
      final byId = {for (final r in result.records) r['id']: r};
      expect(byId['a']!['title'], 'الجبر المحدث');
      expect(SectionRecordOps.historyOf(byId['a']!).first['title'], 'الجبر');
      expect(byId['imp1']!['status'], 'active');
    });

    test('JSON import and malformed input', () {
      final json = jsonEncode([
        {'title': 'من JSON', 'status': 'bogus', 'priority': 7}
      ]);
      final r = SectionRecordOps.import([], json, t1, newId: (i) => 'j$i');
      expect(r.records.single['status'], 'new');
      expect(r.records.single['priority'], 2);
      expect(
          () => SectionRecordOps.import([], 'title\n"غير مغلق', t1,
              newId: (i) => '$i'),
          throwsFormatException);
      expect(
          () => SectionRecordOps.import([], 'body\nx', t1, newId: (i) => '$i'),
          throwsFormatException,
          reason: 'title column required');
    });
  });

  test('operation log is bounded and newest first', () {
    var log = <Map<String, dynamic>>[];
    for (var i = 0; i < SectionRecordOps.maxLogEntries + 5; i++) {
      log = SectionRecordOps.logAppend(log, 'edit', ['id$i'], t0);
    }
    expect(log.length, SectionRecordOps.maxLogEntries);
    expect(log.first['ids'], ['id${SectionRecordOps.maxLogEntries + 4}']);
  });
}
