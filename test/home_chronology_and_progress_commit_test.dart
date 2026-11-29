import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_activity_chronology.dart';
import 'package:smart_horizons_academy/core/home/home_progress_coordinator.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

/// Section 01 Home activity ordering and the guarded lesson-progress commit.
void main() {
  group('HomeActivityChronology', () {
    test(
        'orders by instant across UTC and offset timestamps, skipping invalid ones',
        () {
      final rows = [
        {'id': 'b', 'timestamp': '2026-11-16T12:00:00+03:00'}, // 09:00Z
        {'id': 'bad', 'timestamp': 'not a date'},
        {'id': 'none'},
        {'id': 't1', 'timestamp': '2026-11-16T10:00:00Z'},
        {'id': 't2', 'timestamp': '2026-11-16T10:00:00Z'},
      ];
      final ids =
          HomeActivityChronology.newestFirst(rows).map((r) => r['id']).toList();
      // Equal instants keep their input order; the +03:00 row is older than 10:00Z.
      expect(ids, ['t1', 't2', 'b']);
    });

    test('empty input gives an empty list', () {
      expect(HomeActivityChronology.newestFirst(const []), isEmpty);
    });
  });

  group('HomeProgressCoordinator.commit', () {
    late Directory dir;
    late Box<String> box;
    late LocalStore store;
    final nodes = [
      {'id': 's', 'title': 'قطاع', 'level': 0},
      {'id': 'l1', 'title': 'درس الأول', 'level': 5, 'parentId': 's'},
    ];

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('home_commit_');
      Hive.init(dir.path);
      box = await Hive.openBox<String>(
          'commit_${DateTime.now().microsecondsSinceEpoch}');
      store = LocalStore.fromBox(box);
      await store.writeRecords(LearningGraph.key, nodes);
      await store.writeRecords(LessonProgress.key, []);
    });

    tearDown(() async {
      await box.deleteFromDisk();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('marks a lesson when the graph and progress snapshots are current',
        () async {
      final now = DateTime.utc(2026, 11, 16, 8);
      final next = await HomeProgressCoordinator.commit(
          store: store,
          nodes: nodes,
          before: const [],
          nodeId: 'l1',
          status: 2,
          now: now);
      expect(next.single['id'], 'l1');
      expect(next.single['status'], 2);
      expect(next.single['completedAt'], now.toIso8601String());
      expect(store.readRecords(LessonProgress.key).single['status'], 2);
    });

    test(
        'a graph changed in another screen rejects the commit and writes nothing',
        () async {
      final stale = [
        ...nodes,
        {'id': 'l2', 'title': 'درس ثان', 'level': 5, 'parentId': 's'}
      ];
      await expectLater(
        HomeProgressCoordinator.commit(
            store: store,
            nodes: stale,
            before: const [],
            nodeId: 'l1',
            status: 1),
        throwsStateError,
      );
      expect(store.readRecords(LessonProgress.key), isEmpty);
    });

    test('a progress snapshot that no longer matches the store is rejected',
        () async {
      await store.writeRecords(LessonProgress.key, [
        {
          'id': 'l1',
          'status': 1,
          'updatedAt': '2026-11-16T07:00:00Z',
          'completedAt': null
        },
      ]);
      await expectLater(
        HomeProgressCoordinator.commit(
            store: store,
            nodes: nodes,
            before: const [],
            nodeId: 'l1',
            status: 2),
        throwsStateError,
      );
      expect(store.readRecords(LessonProgress.key).single['status'], 1);
    });

    test('a section or unknown node cannot be marked', () async {
      await expectLater(
        HomeProgressCoordinator.commit(
            store: store,
            nodes: nodes,
            before: const [],
            nodeId: 's',
            status: 1),
        throwsFormatException,
      );
      await expectLater(
        HomeProgressCoordinator.commit(
            store: store,
            nodes: nodes,
            before: const [],
            nodeId: 'missing',
            status: 1),
        throwsFormatException,
      );
    });

    test('an out-of-range status is rejected before any read or write',
        () async {
      await expectLater(
        HomeProgressCoordinator.commit(
            store: store,
            nodes: nodes,
            before: const [],
            nodeId: 'l1',
            status: 3),
        throwsFormatException,
      );
      expect(jsonDecode(store.read(LessonProgress.key)!), isEmpty);
    });
  });
}
