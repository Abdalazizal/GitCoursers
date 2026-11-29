import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/home/home_plan_coordinator.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/storage/plan_storage.dart';

/// In-memory stand-in for LocalStore. Its compare-and-set mirrors
/// LocalStore.writeRecordsBatch so the coordinator's use of expectedRaw is
/// exercised. The real Hive-backed CAS is NOT covered by this test.
class MemoryPlanStorage implements PlanStorage {
  final Map<String, String> data = {};
  int batchCalls = 0;

  @override
  String? read(String key) => data[key];

  @override
  List<Map<String, dynamic>> readRecords(String key) {
    final raw = data[key];
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<void> writeRecordsBatch(
    Map<String, List<Map<String, dynamic>>> updates, {
    Map<String, String?>? expectedRaw,
  }) async {
    batchCalls++;
    if (expectedRaw != null) {
      for (final entry in expectedRaw.entries) {
        if (data[entry.key] != entry.value) {
          throw StateError('تغيرت البيانات أثناء التحرير؛ أعد تحميل الصفحة');
        }
      }
    }
    for (final entry in updates.entries) {
      data[entry.key] = jsonEncode(entry.value);
    }
  }
}

Map<String, dynamic> _task({bool done = false, int minutes = 30}) => {
      'id': 'p1',
      'nodeId': 'n1',
      'title': 'درس',
      'date': '2026-11-13',
      'minutes': minutes,
      'done': done,
    };

Map<String, dynamic> _session() => {
      'id': 'plan:p1',
      'sourcePlanId': 'p1',
      'title': 'درس',
      'startsAt': '2026-11-13T17:00:00',
      'durationMinutes': 30,
      'priority': 'normal',
      'done': false,
    };

MemoryPlanStorage _seeded(
    List<Map<String, dynamic>> plan, List<Map<String, dynamic>> sessions) {
  final store = MemoryPlanStorage();
  store.data[StudyPlan.key] = jsonEncode(plan);
  store.data[StudyPlanner.sessionsKey] = jsonEncode(sessions);
  return store;
}

void main() {
  final now = DateTime.utc(2026, 11, 16, 8);

  test('completing a task updates plan, linked session and audit together',
      () async {
    final before = [_task()];
    final after = [_task(done: true)];
    final sessions = [_session()];
    final store = _seeded(before, sessions);

    final result = await HomePlanCoordinator.commit(
      store: store,
      before: before,
      after: after,
      sessions: sessions,
      now: now,
    );

    expect(store.batchCalls, 1, reason: 'one atomic batch, not per-key writes');
    expect(store.readRecords(StudyPlan.key).single['done'], true);
    expect(store.readRecords(StudyPlanner.sessionsKey).single['done'], true);
    expect(result.sessions.single['done'], true);
    final events = store.readRecords(HomeEventLog.key);
    expect(events.map((e) => e['kind']), contains('completed'));
    expect(events.every((e) => e['entityId'] == 'p1'), isTrue);
  });

  test('stale screen snapshot is rejected and nothing is written', () async {
    final stored = [_task(minutes: 45)];
    final sessions = [_session()];
    final store = _seeded(stored, sessions);
    // Caller still holds the older snapshot (30 minutes) from another view.
    final staleBefore = [_task(minutes: 30)];

    await expectLater(
      HomePlanCoordinator.commit(
        store: store,
        before: staleBefore,
        after: [_task(minutes: 60)],
        sessions: sessions,
        now: now,
      ),
      throwsStateError,
    );
    expect(store.batchCalls, 0);
    expect(store.readRecords(StudyPlan.key).single['minutes'], 45);
  });

  test('invalid plan duration is refused before any write', () async {
    final before = [_task()];
    final store = _seeded(before, [_session()]);

    await expectLater(
      HomePlanCoordinator.commit(
        store: store,
        before: before,
        after: [_task(minutes: 0)], // below the 1-minute floor
        sessions: [_session()],
        now: now,
      ),
      throwsFormatException,
    );
    expect(store.batchCalls, 0);
    expect(store.readRecords(StudyPlan.key).single['minutes'], 30);
  });

  test('calendar row missing required fields is refused before any write',
      () async {
    final before = [_task()];
    final brokenSession = Map<String, dynamic>.from(_session())
      ..remove('durationMinutes');
    final store = _seeded(before, [brokenSession]);

    await expectLater(
      HomePlanCoordinator.commit(
        store: store,
        before: before,
        after: [_task(done: true)],
        sessions: [brokenSession],
        now: now,
      ),
      throwsFormatException,
    );
    expect(store.batchCalls, 0);
    expect(store.readRecords(StudyPlan.key).single['done'], false);
  });

  test('unrelated calendar sessions are left unchanged', () async {
    final before = [_task()];
    final unrelated = Map<String, dynamic>.from(_session())
      ..['id'] = 'free'
      ..remove('sourcePlanId')
      ..['title'] = 'جلسة أخرى';
    final sessions = [_session(), unrelated];
    final store = _seeded(before, sessions);

    final result = await HomePlanCoordinator.commit(
      store: store,
      before: before,
      after: [_task(done: true)],
      sessions: sessions,
      now: now,
    );

    expect(result.sessions.last, unrelated);
    expect(result.sessions.first['done'], true);
  });
}
