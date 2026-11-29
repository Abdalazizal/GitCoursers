import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/performance_profile.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_motion_list.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/catalog_navigation.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fixed children list creates only visible rows', (tester) async {
    var mountedRows = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
      height: 260,
      child: PerformanceScope(
          profile: PerformanceProfile.smooth,
          child: HorizonListView.children(children: [
            for (var i = 0; i < 250; i++)
              Builder(builder: (context) {
                mountedRows++;
                return SizedBox(height: 55, child: Text('مدخل $i'));
              }),
          ])),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('مدخل 0'), findsOneWidget);
    expect(find.text('مدخل 249'), findsNothing);
    expect(mountedRows, lessThan(30));
    expect(tester.takeException(), isNull);
  });

  testWidgets('large expanded catalogue keeps offscreen children lazy',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('shca_v618_catalog_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(directory.path);
        final box = await Hive.openBox<String>('v618_lazy_nav');
        return LocalStore.fromBox(box);
      }))!;
      final appearance = Appearance(store);
      final children = [
        for (var i = 0; i < 210; i++)
          {'id': 'academy_$i', 'title': 'برنامج $i', 'enabled': true}
      ];
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
        width: 340,
        height: 540,
        child: PerformanceScope(
            profile: PerformanceProfile.smooth,
            child: CatalogNavigation(
                store: store,
                appearance: appearance,
                sections: [
                  {
                    'id': 'section_02',
                    'title': 'الأكاديمية',
                    'enabled': true,
                    'children': children
                  }
                ],
                selectedId: 'section_02',
                onSelected: (_) {},
                onOpenChild: (_, __) {})),
      ))));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('الأقسام التعليمية'));
      await tester.pumpAndSettle();
      expect(find.text('برنامج 0'), findsWidgets);
      expect(find.text('برنامج 209'), findsNothing);
      expect(find.byType(ListTile).evaluate().length, lessThan(40));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      appearance.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    }
  });

  testWidgets('quality preference persists without changing active palette',
      (tester) async {
    final directory = Directory.systemTemp.createTempSync('shca_v618_quality_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(directory.path);
        final box = await Hive.openBox<String>('v618_profile');
        return LocalStore.fromBox(box);
      }))!;
      final appearance = Appearance(store);
      final originalSeed = appearance.seed;
      await tester.runAsync(() =>
          appearance.update(renderingProfile: PerformanceProfile.showcase));
      final reloaded = Appearance(store);
      expect(reloaded.performanceProfile, PerformanceProfile.showcase);
      expect(reloaded.seed, originalSeed);
      appearance.dispose();
      reloaded.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    }
  });
}
