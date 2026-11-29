import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_charts.dart';

void main() {
  testWidgets('bars show their label and value', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HorizonBarChart(items: const [
      HorizonBarItem(label: 'متأخرة', value: 3),
      HorizonBarItem(label: 'مكتملة', value: 1),
    ]))));
    expect(find.text('متأخرة'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('an empty or all-zero chart shows the empty text instead of bars',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HorizonBarChart(items: const [
      HorizonBarItem(label: 'متأخرة', value: 0),
    ]))));
    expect(find.text('لا توجد بيانات بعد'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
