import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'support/widget_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'library preset changes the global palette, panel radius and saved identity',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('horizons_v437_');
    try {
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        return LocalStore.fromBox(await Hive.openBox<String>('v437_visual'));
      }))!;
      final appearance = Appearance(store);
      await tester.runAsync(() => appearance.applyDesign('Graphite Pro'));
      expect(appearance.activeDesignName, 'Graphite Pro');
      expect(appearance.mode, ThemeMode.dark);
      expect(appearance.theme(Brightness.dark).scaffoldBackgroundColor,
          const Color(0xFF111827));

      await tester.pumpWidget(MaterialApp(
        theme: appearance.theme(Brightness.dark),
        home: const Scaffold(
            body: SizedBox(
                width: 420,
                child: HorizonPanel(onTap: null, child: Text('وحدة تعليمية')))),
      ));
      expect(find.text('وحدة تعليمية'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final restored = Appearance(store);
      expect(restored.activeDesignName, 'Graphite Pro');
      await tester.runAsync(() => restored.update(color: 0xFF2266AA));
      expect(restored.activeDesignName, isNull,
          reason:
              'manual palette edits should not leave a wrong selected preset');
      appearance.dispose();
      restored.dispose();
      await tester.runAsync(store.close);
    } finally {
      await closeHiveInWidgetTest(tester);
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });

  testWidgets(
      'user-selected radius reaches shared panel across academic features',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
          useMaterial3: true,
          cardTheme: CardThemeData(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(27)))),
      home: const Scaffold(
          body: HorizonPanel(onTap: _noop, child: Text('مهمة دراسية'))),
    ));
    final ink = tester.widget<InkWell>(find
        .descendant(
            of: find.byType(HorizonPanel), matching: find.byType(InkWell))
        .first);
    expect(ink.borderRadius, BorderRadius.circular(27));
  });
}

void _noop() {}
