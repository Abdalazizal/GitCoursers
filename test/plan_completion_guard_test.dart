import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

/// Dashboard task completion: the change must touch only the chosen task, and
/// a save based on an outdated snapshot must be refused rather than overwrite.
void main() {
  final now = DateTime(2026, 11, 16, 12);

  test('completeTask marks only the matching task as done', () {
    final plan = [
      {'id': 'a', 'title': 'A', 'date': '2026-11-16', 'done': false},
      {'id': 'b', 'title': 'B', 'date': '2026-11-16', 'done': false},
    ];
    final next = HomeHub.completeTask(plan, 'a', true, now);
    expect(next.firstWhere((e) => e['id'] == 'a')['done'], true);
    expect(next.firstWhere((e) => e['id'] == 'b')['done'], false);
  });

  test('completeTask rejects an unknown id', () {
    expect(
      () => HomeHub.completeTask([
        {'id': 'a', 'date': '2026-11-16', 'done': false}
      ], 'missing', true, now),
      throwsA(isA<FormatException>()),
    );
  });

  group('compare-and-set on the study plan', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('plan_guard_');
    });

    tearDown(() async {
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('a write based on an outdated snapshot is refused and nothing changes',
        () async {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'guard_${DateTime.now().microsecondsSinceEpoch}');
      final store = LocalStore.fromBox(box);

      await store.writeRecords(StudyPlan.key, [
        {'id': 'a', 'done': false}
      ]);
      final snapshotRaw = store.read(StudyPlan.key);

      // Another change lands after the screen took its snapshot.
      await store.writeRecords(StudyPlan.key, [
        {'id': 'a', 'done': false, 'title': 'changed elsewhere'}
      ]);
      final storedBefore = store.read(StudyPlan.key);

      await expectLater(
        store.writeRecordsBatch({
          StudyPlan.key: [
            {'id': 'a', 'done': true}
          ],
        }, expectedRaw: {
          StudyPlan.key: snapshotRaw
        }),
        throwsA(isA<StateError>()),
      );
      expect(store.read(StudyPlan.key), storedBefore);
    });
  });
}
