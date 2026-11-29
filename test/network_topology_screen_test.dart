import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/labs/network_topology_screen.dart';

void main() {
  testWidgets('the default A to B pair is delivered directly with its delay',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: NetworkTopologyScreen()));
    await tester.tap(find.byKey(const ValueKey('evaluate')));
    await tester.pumpAndSettle();
    expect(find.text('وصلت الحزمة مباشرة'), findsOneWidget);
    expect(find.text('زمن تقديري: 1.205 ms'), findsOneWidget);
  });

  testWidgets('choosing C as the receiver routes the packet through the router',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: NetworkTopologyScreen()));
    await tester.tap(find.byKey(const ValueKey('to')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جهاز ج').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('evaluate')));
    await tester.pumpAndSettle();
    expect(find.text('وصلت الحزمة عبر موجّه'), findsOneWidget);
    expect(find.text('زمن تقديري: 4.400 ms'), findsOneWidget);
  });

  testWidgets(
      'the editor adds a host with its address and rejects an empty name',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: NetworkTopologyScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('أضف العقدة'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل اسم العقدة'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'اسم العقدة'), 'جهاز د');
    await tester.enterText(
        find.widgetWithText(TextField, 'العنوان (للمضيف)'), '192.168.1.30');
    await tester.enterText(find.widgetWithText(TextField, 'البادئة'), '24');
    await tester.tap(find.text('أضف العقدة'));
    await tester.pumpAndSettle();
    expect(find.text('جهاز د (n5)'), findsOneWidget);
    expect(find.text('192.168.1.30/24'), findsOneWidget);
  });
}
