import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/academy_program_week_screen.dart';

void main() {
  testWidgets(
      'approved weekly timetable displays only returned sessions and supports paging',
      (tester) async {
    final requests = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: AcademyProgramWeekScreen(
      programId: 'program_1',
      cohortId: 'cohort_1',
      onRequest: (action, values) async {
        expect(action, 'cohortWeek');
        expect(values['programId'], 'program_1');
        expect(values['cohortId'], 'cohort_1');
        requests.add(values['fromDate'] as String);
        return <String, dynamic>{
          'fromDate': values['fromDate'],
          'toDate': '2026-12-31',
          'cohortId': 'cohort_1',
          'cohortTitle': 'شعبة البرمجة المتقدمة',
          'timeZone': 'Asia/Aden',
          'readOnly': true,
          'scope': 'approved_internal_cohort_timetable_and_own_attendance_only',
          'items': <Map<String, dynamic>>[
            {
              'date': values['fromDate'],
              'sessionId': 'session_1',
              'title': 'أساسيات البرمجة',
              'startMinute': 600,
              'endMinute': 660,
              'rescheduled': false,
              'attendance': {'state': 'approved', 'studentStatus': 'present'},
            }
          ],
        };
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('شعبة البرمجة المتقدمة'), findsOneWidget);
    expect(find.text('أساسيات البرمجة'), findsOneWidget);
    expect(find.text('حاضر'), findsOneWidget);
    expect(find.textContaining('SIS/LMS'), findsOneWidget);
    await tester.tap(find.text('الأسبوع التالي'));
    await tester.pumpAndSettle();
    expect(requests.length, 2);
    expect(requests.first, isNot(requests.last));
    expect(find.text('أساسيات البرمجة'), findsOneWidget);
  });
}
