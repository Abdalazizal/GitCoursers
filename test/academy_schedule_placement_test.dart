import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_schedule_placement.dart';

void main() {
  Map<String, dynamic> plan() => {
        'days': [
          for (var d = 0; d < 7; d++)
            {
              'day': d,
              'enabled': true,
              'slots': d == 0
                  ? [
                      {
                        'id': 'one',
                        'startSecond': 32401,
                        'endSecond': 32402,
                        'track': 'main',
                        'sessionId': 'official_1',
                        'resourceId': 'room_1',
                        'lessonId': 'lesson_1',
                      },
                      {
                        'id': 'two',
                        'startSecond': 32800,
                        'endSecond': 33000,
                        'track': 'main',
                        'sessionId': '',
                      },
                    ]
                  : <Map<String, dynamic>>[],
            }
        ]
      };
  test(
      'second-level time is exact; official booking must be explicitly detached',
      () {
    final initial = plan();
    expect(
        () => AcademySchedulePlacement.move(initial,
            id: 'one',
            sourceDay: 0,
            targetDay: 1,
            track: 'main',
            startSecond: 32401),
        throwsStateError);
    final changed = AcademySchedulePlacement.move(initial,
        id: 'one',
        sourceDay: 0,
        targetDay: 1,
        track: 'main',
        startSecond: 32401,
        detachOfficialSession: true);
    final moved = (changed['days'] as List)[1]['slots'][0];
    expect(moved['startSecond'], 32401);
    expect(moved['endSecond'], 32402);
    expect(moved['sessionId'], '');
    expect(moved['resourceId'], 'room_1');
    expect(((initial['days'] as List)[0]['slots'] as List).length, 2);
  });
  test('time collisions reject; parallel tracks remain independent', () {
    expect(
        () => AcademySchedulePlacement.move(plan(),
            id: 'one',
            sourceDay: 0,
            targetDay: 0,
            track: 'main',
            startSecond: 32900,
            detachOfficialSession: true),
        throwsStateError);
    final changed = AcademySchedulePlacement.move(plan(),
        id: 'one',
        sourceDay: 0,
        targetDay: 0,
        track: 'lab',
        startSecond: 32900,
        detachOfficialSession: true);
    expect((changed['days'] as List)[0]['slots'][1]['track'], 'lab');
  });
  test('resizing cannot intersect another activity or mutate approved session',
      () {
    expect(
        () => AcademySchedulePlacement.resize(plan(),
            id: 'one', day: 0, deltaSeconds: 500, detachOfficialSession: true),
        throwsStateError);
    expect(
        () => AcademySchedulePlacement.resize(plan(),
            id: 'one', day: 0, deltaSeconds: 1),
        throwsStateError);
    final changed = AcademySchedulePlacement.resize(plan(),
        id: 'one', day: 0, deltaSeconds: 1, detachOfficialSession: true);
    expect((changed['days'] as List)[0]['slots'][0]['endSecond'], 32403);
  });
  test(
      'bulk template copies to selected days without cloning official session bindings',
      () {
    final original = plan();
    final changed = AcademySchedulePlacement.copyDay(original,
        sourceDay: 0,
        targetDays: {1, 3},
        replaceExisting: true,
        newId: (day, index) => 'copied_${day}_$index');
    expect((changed['days'] as List)[1]['slots'][0]['id'], 'copied_1_0');
    expect((changed['days'] as List)[3]['slots'][0]['sessionId'], '');
    expect((changed['days'] as List)[3]['slots'][0]['resourceId'], 'room_1');
    expect((original['days'] as List)[1]['slots'], isEmpty);
  });
  test('merging a day template never silently overwrites occupied time', () {
    final original = plan();
    (original['days'] as List)[1]['slots'].add({
      'id': 'existing',
      'startSecond': 32401,
      'endSecond': 32490,
      'track': 'main',
      'sessionId': ''
    });
    expect(
        () => AcademySchedulePlacement.copyDay(original,
            sourceDay: 0,
            targetDays: {1},
            replaceExisting: false,
            newId: (day, index) => 'copy_${day}_$index'),
        throwsStateError);
  });
  test('out of range and disabled day are rejected', () {
    final initial = plan();
    (initial['days'] as List)[2]['enabled'] = false;
    expect(
        () => AcademySchedulePlacement.move(initial,
            id: 'one',
            sourceDay: 0,
            targetDay: 2,
            track: 'main',
            startSecond: 30000),
        throwsStateError);
    expect(
        () => AcademySchedulePlacement.move(plan(),
            id: 'one',
            sourceDay: 0,
            targetDay: 0,
            track: 'main',
            startSecond: 86400),
        throwsStateError);
  });
}
