import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  test('daily journey fits time limit and does not mark original task done',
      () {
    final ranked = <Map<String, dynamic>>[
      {
        'type': 'task',
        'id': 'a',
        'title': 'الرياضيات',
        'reason': 'مستحقة اليوم',
        'minutes': 25
      },
      {
        'type': 'lesson',
        'id': 'b',
        'title': 'الفيزياء',
        'reason': 'بدأ ولم يكتمل',
        'minutes': 40
      },
    ];
    final draft =
        HomeJourney.draft(ranked, minutes: 30, now: DateTime(2026, 11, 13, 12));
    final steps = draft['steps'] as List;
    expect(steps.length, 2);
    expect(steps.first['minutes'], 25);
    expect(steps.last['minutes'], 5);
    expect(HomeJourney.validate([draft]), isEmpty);
    final after = HomeJourney.setStep([draft], draft['id'].toString(), 'step_1',
        true, DateTime(2026, 11, 13, 13));
    expect(HomeJourney.doneCount(after.single), 1);
    expect(ranked.first['done'], isNull);
    final reopened = HomeJourney.setStep(after, draft['id'].toString(),
        'step_1', false, DateTime(2026, 11, 13, 14));
    expect((reopened.single['steps'] as List).first['completedAt'], isNull);
  });
  test('rejects time overruns and absent step references', () {
    final draft = HomeJourney.draft([
      {'type': 'task', 'id': 'a', 'title': 'a', 'minutes': 20}
    ], minutes: 20, now: DateTime(2026, 11, 13));
    expect(
        () => HomeJourney.setStep([draft], draft['id'].toString(), 'missing',
            true, DateTime(2026, 11, 13)),
        throwsFormatException);
    final bad = {...draft, 'minutes': 1};
    expect(HomeJourney.validate([bad]), isNotEmpty);
  });
}
