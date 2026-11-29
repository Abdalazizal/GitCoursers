import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_slots.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';

void main() {
  test('academic calendar appointment blocks its interval', () {
    final now = DateTime(2026, 11, 19, 7);
    final event = AcademicCalendar.create(
        id: 'exam1',
        title: 'Exam',
        startsAt: DateTime(2026, 11, 19, 8),
        endsAt: DateTime(2026, 11, 19, 9));
    final slots = HomeRecommendationSlots.suggest(
        tasks: [],
        now: now,
        durationSeconds: 1800,
        calendarEvents: [event],
        limit: 1);
    expect(slots.single, DateTime(2026, 11, 19, 9));
  });

  test('daily capacity prevents additional lesson on a full day', () {
    final slots = HomeRecommendationSlots.suggest(
        tasks: [
          {'id': 'a', 'date': '2026-11-19', 'minutes': 60, 'done': false}
        ],
        now: DateTime(2026, 11, 19, 7),
        durationSeconds: 1800,
        dailyCapacityMinutes: 60,
        limit: 1);
    expect(slots.single.day, 20);
  });

  test('slot revalidation rejects a new calendar collision', () {
    final now = DateTime(2026, 11, 19, 7);
    final at = DateTime(2026, 11, 19, 9);
    final event = AcademicCalendar.create(
        id: 'meeting1',
        title: 'Meeting',
        startsAt: at,
        endsAt: at.add(const Duration(hours: 1)));
    expect(
        HomeRecommendationSlots.isAvailable(
            at: at,
            now: now,
            durationSeconds: 1500,
            tasks: [],
            calendarEvents: [event]),
        isFalse);
  });
}
