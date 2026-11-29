import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';
import 'package:smart_horizons_academy/core/home/home_intelligence.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  test('One-minute focus and calendar sessions are valid', () {
    final active = <String, dynamic>{
      'id': 'focus-1',
      'title': 'مراجعة سريعة',
      'seconds': 0,
      'targetMinutes': 1,
      'startedAt': null,
    };
    expect(HomeFocus.validateActive([active]), isEmpty);
    expect(
        HomeFocus.validateActive([
          {...active, 'targetMinutes': 481}
        ]),
        isNotEmpty);
    final start = DateTime(2026, 11, 18, 12);
    final session = {
      'id': 'session-1',
      'title': 'مراجعة سريعة',
      'startsAt': start.toIso8601String(),
      'durationMinutes': 1,
      'priority': 'normal',
      'done': false,
    };
    expect(StudyPlanner.validSession(session), isTrue);
    expect(
        StudyPlanner.validSession({...session, 'durationMinutes': 0}), isFalse);
  });
  test('Local planner respects one-minute budget and custom breaks', () {
    final ranked = [
      {
        'type': 'task',
        'id': 't1',
        'title': 'مهمة',
        'minutes': 25,
        'reason': 'اليوم'
      },
    ];
    final blocks = HomeIntelligence.sessionPlan(ranked, availableMinutes: 1);
    expect(blocks.single['blockMinutes'], 1);
    final start = DateTime(2026, 11, 18, 12);
    final draft =
        HomeIntelligence.calendarDraft([], blocks, start, breakMinutes: 12);
    expect(draft.single['durationMinutes'], 1);
    expect(draft.single['startsAt'], start.toIso8601String());
  });
}
