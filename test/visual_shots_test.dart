// Phone screenshots of chosen screens with the real typeface (V6.207 phase 7).
//
// Off by default. Run, for example:
//   flutter test test/visual_shots_test.dart \
//     --dart-define=SHOTS=HomeScreen,KnowledgeStudioScreen \
//     --dart-define=SHOTS_OUT=build/shots/before
// Each screen is drawn on a 411x914 phone at text scale 1.0 and 1.2 (the
// size the user's phone uses), with the IBM Plex Sans Arabic typeface and the
// Material icon font, then saved at the top and after scrolling down twice.
// SHOTS=ALL draws every screen; SHOTS_PAGES=1 keeps only the top image;
// SHOTS_DARK=true uses the dark theme.
// It draws screens; it asserts nothing about them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/auth/auth_gate.dart';

import 'support/widget_hive.dart';
import 'v6207_screen_smoke_test.dart' as smoke;

const shots = String.fromEnvironment('SHOTS');
const out = String.fromEnvironment('SHOTS_OUT', defaultValue: 'build/shots');
const scales = String.fromEnvironment('SHOTS_SCALES', defaultValue: '1.2');
const _width = int.fromEnvironment('SHOTS_WIDTH', defaultValue: 411);
const _height = int.fromEnvironment('SHOTS_HEIGHT', defaultValue: 914);
const width = _width * 1.0;
// Images per screen: the top, then after each scroll (1 = the top only).
const pages = int.fromEnvironment('SHOTS_PAGES', defaultValue: 3);
const height = _height * 1.0;
// SHOTS_DARK=true draws the screens in the dark theme.
const dark = bool.fromEnvironment('SHOTS_DARK');

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(
          Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
    }
    await loader.load();
  }

  const plex = 'assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic';
  await family('IBMPlexSansArabic', [
    '$plex-Regular.ttf',
    '$plex-Medium.ttf',
    '$plex-SemiBold.ttf',
    '$plex-Bold.ttf'
  ]);
  final sdk = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final icons =
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(icons).existsSync()) await family('MaterialIcons', [icons]);
}

/// States the smoke map does not hold.
final extra = <String, smoke.ScreenBuilder>{
  'SignInNotConfigured': (store, appearance) => SignInScreen(
      cloudAvailable: false,
      notConfigured: true,
      onGuest: () {},
      onRetry: () {}),
  'SignInOffline': (store, appearance) =>
      SignInScreen(cloudAvailable: false, onGuest: () {}, onRetry: () {}),
};

void main() {
  WidgetHive.register();
  testWidgets('phone screenshots', (tester) async {
    await tester.runAsync(_loadFonts);
    final dir = WidgetHive.tempDir('shots_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('shots'));
    }))!;
    final appearance = Appearance(store);
    tester.view.physicalSize = const Size(width * 2, height * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    Directory(out).createSync(recursive: true);
    // SHOTS=ALL draws every screen the smoke test knows, plus [extra].
    final names = shots == 'ALL'
        ? [...smoke.screens.keys, ...extra.keys]
        : shots.split(',');
    for (final name in names) {
      final build = smoke.screens[name] ?? extra[name];
      if (build == null) {
        stderr.writeln('unknown screen $name');
        continue;
      }
      for (final scale in scales.split(',').map(double.parse)) {
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme:
                    appearance.theme(dark ? Brightness.dark : Brightness.light),
                builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: Directionality(
                        textDirection: TextDirection.rtl, child: child!)),
                home: build(store, appearance))));
        await settleStorage(tester, rounds: 12, settle: false);
        for (var page = 0; page < pages; page++) {
          await tester.pump(const Duration(milliseconds: 400));
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final bytes = await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            return data!.buffer.asUint8List();
          });
          File('$out/${name}_s${scale}_p$page.png').writeAsBytesSync(bytes!);
          final scrollables = find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down);
          if (page == pages - 1 || scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.first, Offset(0, -height * .75),
              warnIfMissed: false);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await settleStorage(tester, rounds: 1, settle: false);
        tester.takeException();
      }
    }
  }, skip: shots.isEmpty, timeout: const Timeout(Duration(minutes: 90)));
}
