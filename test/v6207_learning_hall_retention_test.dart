import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/learning_hall_retention_screen.dart';

/// academyLearningHallRetention had no caller: the retention policy for
/// private learning-hall journals could not be previewed or applied.
void main() {
  Future<List<Map<String, dynamic>>> open(WidgetTester tester,
      {String? failWith}) async {
    final requests = <Map<String, dynamic>>[];
    Future<Map<String, dynamic>> server(Map<String, dynamic> data) async {
      requests.add(data);
      if (failWith != null) throw Exception(failWith);
      return data['mode'] == 'dry_run'
          ? {
              'mode': 'dry_run',
              'examined': 12,
              'eligible': 4,
              'retained': 7,
              'review': 1,
              'deleted': 0,
              'conflicts': 0
            }
          : {
              'mode': 'execute',
              'examined': 12,
              'eligible': 4,
              'retained': 7,
              'review': 1,
              'deleted': 3,
              'conflicts': 1
            };
    }

    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: LearningHallRetentionScreen(
            institutionId: 'inst_1', caller: server)));
    return requests;
  }

  testWidgets('dry run first, then confirmed execution with an approval id',
      (tester) async {
    final requests = await open(tester);
    expect(find.text('تنفيذ الحذف المعتمد'), findsNothing);
    await tester.tap(find.text('معاينة دون حذف'));
    await tester.pumpAndSettle();
    expect(requests.single, {
      'institutionId': 'inst_1',
      'category': 'private_journal',
      'mode': 'dry_run',
      'limit': 50
    });
    expect(find.text('مؤهل للحذف: 4'), findsOneWidget);

    // Execution without an approval id never reaches the server.
    await tester.tap(find.text('تنفيذ الحذف المعتمد'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل معرف الاعتماد المستقل للتنفيذ.'), findsOneWidget);
    expect(requests.length, 1);

    await tester.enterText(
        find.widgetWithText(TextField, 'معرف الاعتماد المستقل للتنفيذ'),
        'appr_42');
    await tester.tap(find.text('تنفيذ الحذف المعتمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(requests.length, 1, reason: 'cancelled confirmation');

    await tester.tap(find.text('تنفيذ الحذف المعتمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تنفيذ'));
    await tester.pumpAndSettle();
    expect(requests.last['mode'], 'execute');
    expect(requests.last['approvalId'], 'appr_42');
    expect(find.text('حُذف: 3'), findsOneWidget);
    expect(find.text('تغير منذ المعاينة: 1'), findsOneWidget);
  });

  testWidgets('server refusals are explained', (tester) async {
    await open(tester, failWith: 'retention_policy_not_configured');
    await tester.tap(find.text('معاينة دون حذف'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد سياسة احتفاظ معتمدة لهذه المؤسسة بعد.'),
        findsOneWidget);
  });

  testWidgets('batch size is bounded before calling the server',
      (tester) async {
    final requests = await open(tester);
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.tap(find.text('معاينة دون حذف'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(find.textContaining('من 1 إلى 100'), findsOneWidget);
  });
}
