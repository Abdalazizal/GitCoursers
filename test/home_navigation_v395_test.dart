import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_motion_list.dart';
import 'package:smart_horizons_academy/features/home/navigation/home_navigation_policy.dart';
import 'package:smart_horizons_academy/features/home/navigation/home_route_keys.dart';

void main() {
  test('student home tile has one stable dashboard destination', () {
    expect(HomeRouteKeys.isLearnerBoard('section_01', 'section_01_item_01'),
        isTrue);
    expect(HomeRouteKeys.isLearnerBoard('section_01', 'section_01_item_02'),
        isFalse);
    expect(HomeRouteKeys.isLearnerBoard('section_02', 'section_01_item_01'),
        isFalse);
    expect(HomeRouteKeys.isLearnerBoard('section_01', null), isFalse);
  });

  test('returning from an unchanged page does not force catalogue reload', () {
    expect(HomeNavigationPolicy.needsCatalogReload('[]', '[]'), isFalse);
    expect(HomeNavigationPolicy.needsCatalogReload(null, null), isFalse);
    expect(HomeNavigationPolicy.needsCatalogReload('[]', '[{}]'), isTrue);
  });

  testWidgets('long lists only animate the first four entries', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: HorizonListView.children(children: [
        for (var i = 0; i < 16; i++)
          SizedBox(height: 24, child: Text('البند $i')),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.byType(HorizonStaggerIn), findsNWidgets(4));
    expect(find.text('البند 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the native bottom sheet has a working dismiss barrier',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: Builder(
          builder: (context) => TextButton(
                onPressed: () => horizonShowBottomSheet<void>(
                    context: context,
                    builder: (_) => const SizedBox(
                        height: 200,
                        child: Center(child: Text('قائمة اختبار')))),
                child: const Text('افتح القائمة'),
              )),
    )));
    await tester.tap(find.text('افتح القائمة'));
    await tester.pumpAndSettle();
    expect(find.text('قائمة اختبار'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('قائمة اختبار'), findsNothing);
  });
}
