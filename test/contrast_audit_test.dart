// Text contrast audit (WCAG 2.x AA, 1.4.3) for every screen the smoke test
// knows, in the light and dark themes, with the bundled Arabic font.
//
//   flutter test test/contrast_audit_test.dart --dart-define=CONTRAST=ALL
//   flutter test test/contrast_audit_test.dart --dart-define=CONTRAST=HomeScreen
//
// Uses Flutter's own textContrastGuideline (4.5:1 for normal text, 3:1 for
// large text) on what is visible when the screen opens, at a phone size.
// Writes build/contrast_audit.json. Skipped unless CONTRAST is given.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

import 'support/widget_hive.dart';
import 'v6207_screen_smoke_test.dart' as smoke;

const only = String.fromEnvironment('CONTRAST');

/// Folder for a picture of each failing screen, to check findings by eye.
const shotsDir = String.fromEnvironment('CONTRAST_SHOTS');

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

/// One finding per text node: its label, the ratio found and the one needed.
final _finding = RegExp(
    r'label: "([^"]*)"[\s\S]*?Expected contrast ratio of at least ([\d.]+) but found ([\d.]+)');

void main() {
  WidgetHive.register();
  testWidgets('text contrast of every screen', (tester) async {
    await tester.runAsync(_loadFonts);
    final semantics = tester.ensureSemantics();
    final dir = WidgetHive.tempDir('contrast_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('contrast'));
    }))!;
    final appearance = Appearance(store);
    tester.view.physicalSize = const Size(411 * 2, 914 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final names = only == 'ALL' ? smoke.screens.keys.toList() : only.split(',');
    final report = <String, Map<String, Object>>{};
    for (final brightness in Brightness.values) {
      final results = <String, Object>{};
      for (final name in names) {
        final build = smoke.screens[name];
        if (build == null) continue;
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appearance.theme(brightness),
                builder: (context, child) => Directionality(
                    textDirection: TextDirection.rtl, child: child!),
                home: build(store, appearance))));
        await settleStorage(tester, rounds: 12, settle: false);
        try {
          final evaluation = await textContrastGuideline.evaluate(tester);
          final found = [
            for (final m in _finding.allMatches(evaluation.reason ?? ''))
              {
                'text': m.group(1)!,
                'needed': double.parse(m.group(2)!),
                'found': double.parse(m.group(3)!),
              }
          ];
          results[name] = {
            'passed': evaluation.passed,
            if (!evaluation.passed) 'findings': found,
            if (!evaluation.passed && found.isEmpty)
              'reason': (evaluation.reason ?? '').split('\n').take(4).join(' '),
          };
          if (!evaluation.passed && shotsDir.isNotEmpty) {
            final boundary = key.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final bytes = await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1);
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              return data!.buffer.asUint8List();
            });
            File('$shotsDir/${brightness.name}_$name.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(bytes!);
          }
        } catch (e) {
          results[name] = {'error': '$e'};
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await settleStorage(tester, rounds: 1, settle: false);
        tester.takeException();
      }
      report[brightness.name] = results;
    }
    semantics.dispose();
    File('build/contrast_audit.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(report));
    for (final entry in report.entries) {
      final r = entry.value.values.cast<Map>();
      stdout.writeln('${entry.key}: screens ${r.length}, '
          'passed ${r.where((x) => x['passed'] == true).length}, '
          'errors ${r.where((x) => x.containsKey('error')).length}');
    }
  }, skip: only.isEmpty, timeout: const Timeout(Duration(minutes: 90)));
}
