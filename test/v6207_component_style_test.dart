import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/component_style.dart';
import 'package:smart_horizons_academy/app/horizon_theme_extension.dart';
import 'package:smart_horizons_academy/app/widgets/component_studio.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

import 'support/widget_hive.dart';

void main() {
  WidgetHive.register();

  test('settings survive a round trip and damaged values fall back', () {
    const custom = ComponentStyle(
        buttonShape: ButtonShape.pill,
        controlSize: ControlSize.large,
        cardStyle: CardStyle.outlined,
        density: UiDensity.compact,
        typeface: Typeface.system,
        badgeStyle: BadgeStyle.solid);
    expect(ComponentStyle.fromJson(custom.toJson()), custom);
    expect(ComponentStyle.fromJson({'buttonShape': 'triangle', 'density': 3}),
        ComponentStyle.defaults);
    expect(ComponentStyle.fromJson('not a map'), ComponentStyle.defaults);
  });

  test('a choice is saved and read back at the next start', () async {
    final dir = WidgetHive.tempDir('components_persist_');
    Hive.init(dir.path);
    final store = LocalStore.fromBox(await Hive.openBox<String>('persist'));
    final a = Appearance(store);
    await a.updateComponents(const ComponentStyle(
        buttonShape: ButtonShape.square, cardStyle: CardStyle.flat));
    final restored = Appearance(store);
    expect(restored.components.buttonShape, ButtonShape.square);
    expect(restored.components.cardStyle, CardStyle.flat);
    await restored.reset();
    expect(Appearance(store).components, ComponentStyle.defaults);
    await store.close();
  });

  Future<Appearance> appearanceIn(WidgetTester tester, String box) async {
    final dir = WidgetHive.tempDir('components_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>(box));
    }))!;
    return Appearance(store);
  }

  testWidgets('the theme follows every component setting', (tester) async {
    final a = await appearanceIn(tester, 'theme_tokens');
    var t = a.theme(Brightness.light);
    expect(t.textTheme.bodyMedium?.fontFamily, Appearance.fontFamily);
    expect(t.filledButtonTheme.style?.minimumSize?.resolve({})?.height, 48);
    // Titles keep Material's sizes (the base text styles carry none, so the
    // theme must state them, or titles fall back to 14).
    expect(t.appBarTheme.titleTextStyle?.fontSize, 22);
    expect(t.dialogTheme.titleTextStyle?.fontSize, 22);
    expect(t.listTileTheme.titleTextStyle?.fontSize, 16);
    expect(t.listTileTheme.subtitleTextStyle?.fontSize, 14);

    await tester.runAsync(() => a.updateComponents(const ComponentStyle(
        buttonShape: ButtonShape.pill,
        controlSize: ControlSize.large,
        cardStyle: CardStyle.outlined,
        density: UiDensity.compact,
        typeface: Typeface.system,
        badgeStyle: BadgeStyle.outlined)));
    t = a.theme(Brightness.light);
    expect(t.filledButtonTheme.style?.shape?.resolve({}), isA<StadiumBorder>());
    expect(
        t.outlinedButtonTheme.style?.shape?.resolve({}), isA<StadiumBorder>());
    expect(t.filledButtonTheme.style?.minimumSize?.resolve({})?.height, 56);
    expect(t.cardTheme.elevation, 0);
    expect(t.visualDensity, const VisualDensity(horizontal: -2, vertical: -2));
    expect(t.textTheme.bodyMedium?.fontFamily, isNot(Appearance.fontFamily));
    expect(
        t.extension<HorizonThemeExtension>()?.badgeStyle, BadgeStyle.outlined);
  });

  testWidgets('choosing in the studio saves and redraws at once',
      (tester) async {
    final a = await appearanceIn(tester, 'studio');
    await tester.binding.setSurfaceSize(const Size(900, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(AnimatedBuilder(
        animation: a,
        builder: (_, __) => MaterialApp(
            theme: a.theme(Brightness.light),
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
                body: SingleChildScrollView(
                    child: ComponentStudio(appearance: a))))));
    await tester.tap(find.text('كبسولة'));
    await tester.pump();
    await tester.tap(find.text('مصمتة'));
    await tester.pump();
    expect(a.components.buttonShape, ButtonShape.pill);
    expect(a.components.badgeStyle, BadgeStyle.solid);
    final badge = tester.widget<Container>(find
        .descendant(
            of: find.byType(HorizonIconBadge), matching: find.byType(Container))
        .first);
    expect(
        (badge.decoration as BoxDecoration).color,
        Theme.of(tester.element(find.byType(HorizonIconBadge).first))
            .colorScheme
            .primary);
    await tester.tap(find.text('استعادة المكونات الافتراضية'));
    await tester.pump();
    expect(a.components, ComponentStyle.defaults);
  });
}
