import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/features/home/widgets/persistent_study_timer.dart';

void main() {
  test('precise duration below five minutes is accepted', () {
    final row = <String, dynamic>{
      'id': 'x',
      'nodeId': 'manual',
      'title': 'مراجعة',
      'date': '2026-11-18',
      'minutes': 1,
      'durationSeconds': 17,
      'done': false
    };
    expect(StudyPlan.validate([row]), isEmpty);
    expect(StudyDuration.seconds(row), 17);
    expect(StudyDuration.label(row), '17 ثانية');
    expect(StudyPlan.summary([row])['durationSeconds'], 17);
    expect(
        StudyPlan.validate([
          {...row, 'minutes': 5}
        ]),
        isNotEmpty);
  });

  test('timer uses wall clock across dialog and process lifecycle', () {
    final start = DateTime.utc(2026, 11, 18, 10);
    final running = StudyTimerState(remainingSeconds: 125).start(start);
    final restored = StudyTimerState.decode(running.encode(), 60);
    expect(restored.remainingAt(start.add(const Duration(seconds: 25))), 100);
    final paused = restored.pause(start.add(const Duration(seconds: 25)));
    expect(paused.remainingAt(start.add(const Duration(days: 1))), 100);
    expect(restored.remainingAt(start.add(const Duration(minutes: 3))), 0);
    expect(StudyTimerState.decode('bad', 42).remainingSeconds, 42);
  });
}
