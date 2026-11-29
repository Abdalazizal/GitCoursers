import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_operations_health.dart';
import 'package:smart_horizons_academy/features/administration/widgets/foundation_health_group_card.dart';

void main() {
  test('rejects inconsistent arithmetic and missing groups', () {
    expect(
        () => OperationsHealthGroup.parse({
              'status': 'available',
              'total': 2,
              'attention': 1,
              'unclassified': 0,
              'states': {'failed': 1}
            }, [
              'failed'
            ]),
        throwsFormatException);
    expect(
        () => AcademyOperationsHealth.parse({
              'scope': 'institution_operations_health_stored_counts',
              'institutionId': 'inst',
              'observedAtMs': 1,
              'groups': {},
              'partial': false
            }, 'inst'),
        throwsFormatException);
  });
  testWidgets('unavailable counts are not rendered as zero', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: FoundationHealthGroupCard(
                name: 'المراقبة',
                group: OperationsHealthGroup(
                    'unavailable', null, null, null, {})))));
    expect(find.text('العدادات غير متاحة'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });
  testWidgets('card fits narrow RTL viewport', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
                body: FoundationHealthGroupCard(
                    name: 'إرسال التنبيهات',
                    group: OperationsHealthGroup(
                        'available', 3, 1, 0, {'failed': 1, 'queued': 2}))))));
    expect(tester.takeException(), isNull);
    expect(find.text('حالات للمراجعة: 1'), findsOneWidget);
  });
}
