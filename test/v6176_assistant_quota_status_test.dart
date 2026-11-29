import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_quota_status_model.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_quota_card.dart';

Map<String, dynamic> response() => {
      'policy': {
        'revision': 1,
        'externalEnabled': true,
        'localEnabled': true,
        'dailyLimit': 8,
        'institutionDailyLimit': 1000,
        'localDailyLimit': 30
      },
      'dayUtc': '2026-11-26',
      'externalRemaining': 2,
      'localRemaining': 15
    };
void main() {
  test('quota model validates UTC date and policy limits', () {
    final raw = response();
    final s = AssistantQuotaStatusModel.fromMap(raw);
    expect(s.localRemaining, 15);
    expect(s.externalRemaining, 2);
    expect(
        () =>
            AssistantQuotaStatusModel.fromMap({...raw, 'externalRemaining': 9}),
        throwsFormatException);
    expect(
        () =>
            AssistantQuotaStatusModel.fromMap({...raw, 'dayUtc': '2026-02-30'}),
        throwsFormatException);
  });
  test('disabled mode cannot report nonzero remaining', () {
    final raw = response();
    (raw['policy'] as Map)['externalEnabled'] = false;
    expect(() => AssistantQuotaStatusModel.fromMap(raw), throwsFormatException);
  });
  testWidgets('quota widget shows distinct allowances on narrow screen',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 280,
                child: AssistantQuotaCard(
                    status: AssistantQuotaStatusModel.fromMap(response()))))));
    expect(find.text('بحث محلي: 15 / 30'), findsOneWidget);
    expect(find.text('مزود خارجي: 2 / 8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('unavailable quota is not displayed as zero', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: AssistantQuotaCard(status: null))));
    expect(find.text('تعذر تحديث الحصة.'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
