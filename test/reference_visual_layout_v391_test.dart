import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/reference_design_shell.dart';
import 'package:smart_horizons_academy/app/widgets/premium_stat_grid.dart';

void main() {
  testWidgets(
      'RTL reference split puts primary panel at the right on wide screens',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: ReferenceSplitLayout(
        breakpoint: 900,
        primary: Text('يمين', key: ValueKey('primary')),
        secondary: Text('يسار', key: ValueKey('secondary')),
      )),
    )));
    final first = tester.getTopLeft(find.byKey(const ValueKey('primary')));
    final second = tester.getTopLeft(find.byKey(const ValueKey('secondary')));
    expect(first.dx, greaterThan(second.dx));
  });

  testWidgets('Narrow reference split stacks without overflow', (tester) async {
    tester.view.physicalSize = const Size(380, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: ReferenceSplitLayout(
        primary: Text('أولاً', key: ValueKey('primary')),
        secondary: Text('ثانياً', key: ValueKey('secondary')),
      ),
    )));
    final first = tester.getTopLeft(find.byKey(const ValueKey('primary')));
    final second = tester.getTopLeft(find.byKey(const ValueKey('secondary')));
    expect(first.dy, lessThan(second.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reference assistant labels local answers accurately',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Column(children: [
      ReferenceConversationBubble(text: 'أريد مراجعة الرياضيات'),
      ReferenceConversationBubble(text: 'راجع الدرس الحالي', isAssistant: true),
    ]))));
    expect(find.text('سؤالك'), findsOneWidget);
    expect(find.text('اقتراح محلي'), findsOneWidget);
    expect(find.text('راجع الدرس الحالي'), findsOneWidget);
  });

  testWidgets('Visual hero keeps actions usable without backend calls',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: ReferenceHeroDeck(
          title: 'لوحة',
          subtitle: 'عرض تحليلي',
          icon: Icons.dashboard,
          metrics: const [
            PremiumStat(label: 'سجلات', count: 2, icon: Icons.storage)
          ],
          actions: [
            ReferenceQuickAction(
                label: 'فتح', icon: Icons.open_in_new, onTap: () => taps++)
          ]),
    ))));
    await tester.tap(find.text('فتح'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
