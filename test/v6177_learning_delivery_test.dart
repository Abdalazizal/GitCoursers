import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/inbox/learning_inbox_model.dart';
import 'package:smart_horizons_academy/features/academy/inbox/learning_delivery_preferences_model.dart';
import 'package:smart_horizons_academy/features/academy/inbox/learning_delivery_preferences_card.dart';
import 'package:smart_horizons_academy/features/academy/inbox/learning_inbox_summary.dart';

void main() {
  Map<String, dynamic> pref() => {
        'revision': 1,
        'push': false,
        'email': false,
        'pushAllowed': true,
        'emailAllowed': false,
        'emailNeedsConsent': false,
        'verifiedEmailAvailable': true
      };
  test('delivery preferences require a consistent email consent state', () {
    expect(LearningDeliveryPreferences.fromMap(pref()).pushAllowed, isTrue);
    expect(
        () => LearningDeliveryPreferences.fromMap(
            {...pref(), 'emailNeedsConsent': true}),
        throwsFormatException);
  });
  test('calendar notice parser checks timestamp and supports old notice types',
      () {
    final data = <String, dynamic>{
      'notificationId': 'notice1',
      'courseId': 'course1',
      'eventType': 'calendarReminder',
      'status': 'unread',
      'revision': 1,
      'createdOn': '2026-11-26',
      'eventStartAtMs': 100
    };
    expect(LearningInboxItem.fromMap(data).unread, isTrue);
    expect(() => LearningInboxItem.fromMap({...data, 'eventStartAtMs': null}),
        throwsFormatException);
    expect(
        LearningInboxItem.fromMap(
                {...data, 'eventType': 'approveCourse', 'eventStartAtMs': null})
            .eventType,
        'approveCourse');
  });
  testWidgets('disabled email policy cannot turn on the channel',
      (tester) async {
    bool? email;
    bool? push;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: LearningDeliveryPreferencesCard(
                current: LearningDeliveryPreferences.fromMap(pref()),
                push: false,
                email: false,
                busy: false,
                onPush: (v) => push = v,
                onEmail: (v) => email = v,
                onSave: () {}))));
    final switches = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(switches.at(1)).onChanged, isNull);
    await tester.tap(switches.first);
    await tester.pump();
    expect(push, isTrue);
    expect(email, isNull);
  });
  testWidgets('missing counts show unavailable and not a false zero',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: LearningInboxSummary(counts: null))));
    expect(find.text('—'), findsNWidgets(3));
  });
}
