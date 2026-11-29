import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/home/home_plan_coordinator.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19, 12);
  Map<String, dynamic> task({bool done = false, String title = 'مراجعة'}) => {
        'id': 'activity-hive', 'nodeId': 'manual:activity-hive',
        'title': title, 'date': '2026-11-19', 'minutes': 30, 'done': done,
        'durationSeconds': 1800, // canonical stored form
      };
  Map<String, dynamic> session() => {
        'id': 'plan:activity-hive',
        'sourcePlanId': 'activity-hive',
        'title': 'مراجعة',
        'startsAt': '2026-11-19T17:15:00',
        'durationMinutes': 30,
        'priority': 'normal',
        'done': false,
        'durationSeconds': 1800,
      };
  late Directory dir;
  late Box<String> box;
  late LocalStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v534_hive_');
    Hive.init(dir.path);
    box = await Hive.openBox<String>(
        'v534_${DateTime.now().microsecondsSinceEpoch}');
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

  test('completion and safe undo are persisted with calendar and journal',
      () async {
    await HomePlanCoordinator.commit(
        store: store,
        before: [task()],
        after: [task(done: true)],
        sessions: [session()],
        now: now);
    final journal = store.readRecords(HomeEventLog.key);
    final completed = journal.singleWhere((e) => e['kind'] == 'completed');
    expect(completed['beforeTask'], task());
    expect(store.readRecords(StudyPlanner.sessionsKey).single['done'], true);
    final beforeUndo = store.readRecords(StudyPlan.key);
    final restored = HomeActivityView.undo(
        journal: journal,
        plan: beforeUndo,
        eventId: completed['id'] as String,
        now: now.add(const Duration(minutes: 1)));
    await HomePlanCoordinator.commit(
        store: store,
        before: beforeUndo,
        after: restored,
        sessions: store.readRecords(StudyPlanner.sessionsKey),
        now: now.add(const Duration(minutes: 1)));
    expect(store.readRecords(StudyPlan.key).single['done'], false);
    // A completed calendar appointment remains completed: never erase attendance.
    expect(store.readRecords(StudyPlanner.sessionsKey).single['done'], true);
    expect(store.readRecords(HomeEventLog.key).last['kind'], 'reopened');
    await box.flush();
    final name = box.name;
    await box.close();
    box = await Hive.openBox<String>(name);
    store = LocalStore.fromBox(box);
    expect(store.readRecords(StudyPlan.key).single['done'], false);
    expect(store.readRecords(HomeEventLog.key).last['kind'], 'reopened');
  });

  test('atomic edit with two event kinds can undo its matching snapshot',
      () async {
    final changed = [
      {...task(), 'title': 'مراجعة مكثفة', 'done': true}
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: [task()], updated: changed, existing: [], now: now);
    expect(journal.length, 2);
    final event = journal.firstWhere((e) => e['kind'] == 'completed');
    final restored = HomeActivityView.undo(
        journal: journal,
        plan: changed,
        eventId: event['id'] as String,
        now: now);
    expect(restored.single, task());
  });

  test('later separate event blocks undo even with matching entity', () {
    final first = HomeEventLog.forPlanChange(
        previous: [task()],
        updated: [task(title: 'تعديل أول')],
        existing: [],
        now: now);
    final second = HomeEventLog.forPlanChange(
        previous: [task(title: 'تعديل أول')],
        updated: [task(title: 'تعديل ثان')],
        existing: first,
        now: now.add(const Duration(seconds: 1)));
    expect(
        () => HomeActivityView.undo(
            journal: second,
            plan: [task(title: 'تعديل ثان')],
            eventId: first.single['id'] as String,
            now: now),
        throwsFormatException);
  });
}
