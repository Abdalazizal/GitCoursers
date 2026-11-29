import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_plan_coordinator.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

Map<String, dynamic> task({bool done = false, int minutes = 30}) => {
      'id': 'urgent-hive-1', 'nodeId': 'manual:urgent-hive-1',
      'title': 'مراجعة اختبار', 'date': '2026-11-19',
      // Canonical stored form: LocalStore adds durationSeconds on write.
      'minutes': minutes, 'durationSeconds': minutes * 60, 'done': done,
    };
Map<String, dynamic> session() => {
      'id': 'plan:urgent-hive-1',
      'sourcePlanId': 'urgent-hive-1',
      'title': 'مراجعة اختبار',
      'startsAt': '2026-11-19T17:15:00',
      'durationMinutes': 30,
      'priority': 'normal',
      'done': false,
      'durationSeconds': 1800,
    };

void main() {
  late Directory dir;
  late Box<String> box;
  late LocalStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v529_hive_');
    Hive.init(dir.path);
    box = await Hive.openBox<String>(
        'v529_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box);
    await store.writeRecordsBatch({
      StudyPlan.key: [task()],
      StudyPlanner.sessionsKey: [session()],
    });
  });
  tearDown(() async {
    await box.deleteFromDisk();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Hive commit updates task, linked calendar and event log atomically',
      () async {
    await HomePlanCoordinator.commit(
      store: store,
      before: [task()],
      after: [task(done: true)],
      sessions: [session()],
      now: DateTime.utc(2026, 11, 19, 12),
    );
    expect(store.readRecords(StudyPlan.key).single['done'], true);
    expect(store.readRecords(StudyPlanner.sessionsKey).single['done'], true);
    expect(store.readRecords(HomeEventLog.key), isNotEmpty);
  });

  test('stale task edit rejects without modifying any persisted records',
      () async {
    final originalCalendar = store.read(StudyPlanner.sessionsKey);
    final originalJournal = store.read(HomeEventLog.key);
    await store.writeRecordsBatch({
      StudyPlan.key: [task(minutes: 45)]
    });
    await expectLater(
        HomePlanCoordinator.commit(
          store: store,
          before: [task()],
          after: [task(done: true)],
          sessions: [session()],
          now: DateTime.utc(2026, 11, 19, 12),
        ),
        throwsStateError);
    expect(store.readRecords(StudyPlan.key).single['minutes'], 45);
    expect(store.read(StudyPlanner.sessionsKey), originalCalendar);
    expect(store.read(HomeEventLog.key), originalJournal);
  });

  test('reopening Hive restores the exact scheduled minute', () async {
    await box.flush();
    final saved =
        store.readRecords(StudyPlanner.sessionsKey).single['startsAt'];
    await box.close();
    box = await Hive.openBox<String>(box.name);
    store = LocalStore.fromBox(box);
    expect(
        store.readRecords(StudyPlanner.sessionsKey).single['startsAt'], saved);
    expect(saved, '2026-11-19T17:15:00');
  });
}
