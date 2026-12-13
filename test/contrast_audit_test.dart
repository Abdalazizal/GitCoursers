// Text contrast audit (WCAG 2.x AA, 1.4.3) for every screen the smoke test
// knows, in the light and dark themes, with the bundled Arabic font.
//
//   flutter test test/contrast_audit_test.dart --dart-define=CONTRAST=ALL
//   flutter test test/contrast_audit_test.dart --dart-define=CONTRAST=HomeScreen
//
// Two measurements of what is visible when the screen opens, at a phone size
// (4.5:1 for normal text, 3:1 for large text):
//  * "guideline": Flutter's own textContrastGuideline. It takes the two most
//    common colors from a picture at one pixel per logical pixel, so thin
//    Arabic strokes, blended into the background, can read as low contrast.
//  * "colors": the color the text is drawn with (after any fade) against the
//    background just around its box. This is the measurement the app must
//    pass.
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

/// Text whose drawing color, against the background just around it, is
/// below the WCAG AA ratio: the text nodes Flutter's textContrastGuideline
/// visits (same visibility rules), and every other text drawn on top.
Future<List<Map<String, Object>>> _colorFindings(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  final ratio = 1 / view.flutterView.devicePixelRatio;
  late int width, height;
  final data = await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds, pixelRatio: ratio);
    width = image.width;
    height = image.height;
    final bytes = await image.toByteData();
    image.dispose();
    return bytes!;
  });
  final findings = <Map<String, Object>>[];
  final seen = <RenderObject>{};
  // Floating buttons drawn over the page. Text they partly cover at the
  // opening scroll position is measured against the button; such findings
  // are kept but marked, and counted apart (the text scrolls out from under
  // the button; whether the page leaves room for that is a layout check).
  final fabs = [
    for (final e in find.byType(FloatingActionButton).evaluate())
      if (e.renderObject case final RenderBox b when b.attached && b.hasSize)
        MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size)
  ];

  /// The colors just outside the text box: a ring two pixels out, which is
  /// background (button, chip, card, gradient) rather than the glyphs.
  List<Color> ring(Rect rect) {
    final r = rect.inflate(2);
    final colors = <Color>[];
    void add(int x, int y) {
      if (x < 0 || y < 0 || x >= width || y >= height) return;
      final v = data!.getUint32((y * width + x) * 4);
      colors.add(Color((v << 24) | (v >> 8) & 0xFFFFFFFF));
    }

    final left = r.left.floor(), right = r.right.ceil() - 1;
    final top = r.top.floor(), bottom = r.bottom.ceil() - 1;
    for (var x = left; x <= right; x++) {
      add(x, top);
      add(x, bottom);
    }
    for (var y = top + 1; y < bottom; y++) {
      add(left, y);
      add(right, y);
    }
    return colors;
  }

  void check(Element element) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    // A Text and the RichText it builds draw the same paragraph: once.
    if (!seen.add(box)) return;
    final widget = element.widget;
    // Each run of text with its own style: «الاسم: القيمة» is often drawn
    // in two colors, so every part is measured on its own.
    TextStyle? root;
    InlineSpan? span;
    if (widget is Text) {
      final base = DefaultTextStyle.of(element).style;
      root = widget.style == null || widget.style!.inherit
          ? base.merge(widget.style)
          : widget.style;
      span = widget.textSpan;
    } else if (widget is RichText) {
      span = widget.text;
    } else if (widget is EditableText) {
      root = widget.style;
    }
    final parts = <TextStyle>[];
    void walk(InlineSpan s, TextStyle? inherited) {
      final style = inherited == null ? s.style : inherited.merge(s.style);
      if (s is TextSpan) {
        if ((s.text ?? '').trim().isNotEmpty && style != null) {
          parts.add(style);
        }
        for (final child in s.children ?? const <InlineSpan>[]) {
          walk(child, style);
        }
      }
    }

    if (span != null) {
      walk(span, root);
    } else if (root != null) {
      parts.add(root);
    }
    var opacity = 1.0;
    for (RenderObject? o = box; o != null; o = o.parent) {
      if (o is RenderOpacity) opacity *= o.opacity;
      if (o is RenderAnimatedOpacity) opacity *= o.opacity.value;
    }
    final rect = MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
    final around = ring(rect);
    if (around.length < 8 || opacity < .05) return;
    Map<String, Object>? worst;
    for (final style in parts) {
      final color = style.foreground?.color ?? style.color;
      if (color == null || style.foreground?.shader != null) continue;
      // The ratio that half of the surrounding background reaches: a button
      // or border right next to the text touches one side of the ring only.
      final drawn = color.withValues(alpha: color.a * opacity);
      double on(Color c) =>
          Appearance.contrastRatio(Color.alphaBlend(drawn, c), c);
      final ratios = [for (final c in around) on(c)]..sort();
      final found = ratios[(ratios.length * .5).floor()];
      final behind = around.firstWhere((c) => on(c) == found);
      final ink = Color.alphaBlend(drawn, behind);
      final size = style.fontSize ?? 14;
      final bold = (style.fontWeight ?? FontWeight.w400).value >= 700;
      final needed = size >= 18 || (bold && size >= 14) ? 3.0 : 4.5;
      if (found + .01 >= needed) continue;
      if (worst != null && (worst['found'] as double) <= found) continue;
      worst = {
        'needed': needed,
        'found': double.parse(found.toStringAsFixed(2)),
        'ink': '#${ink.toARGB32().toRadixString(16)}',
        'behind': '#${behind.toARGB32().toRadixString(16)}',
      };
    }
    if (worst == null) return;
    final text = widget is Text
        ? (widget.data ?? widget.textSpan?.toPlainText() ?? '')
        : widget is RichText
            ? widget.text.toPlainText()
            : (widget as EditableText).controller.text;
    findings.add({
      'text': text,
      ...worst,
      if (fabs.any((f) => f.overlaps(rect)))
        'coveredBy': 'FloatingActionButton',
    });
  }

  void visit(SemanticsNode node) {
    if (node.isInvisible ||
        node.isMergedIntoParent ||
        node.flagsCollection.isHidden ||
        node.flagsCollection.isEnabled == ui.Tristate.isFalse) {
      return;
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
    final d = node.getSemanticsData();
    final text = d.label.isEmpty ? d.value : d.label;
    if (text.trim().isEmpty) return;
    find.text(text).hitTestable().evaluate().forEach(check);
  }

  visit(view.owner!.semanticsOwner!.rootSemanticsNode!);
  // Text inside a node that merges its children (a stat card read as one
  // label, «0 المعروض في الصفحات») has no node of its own, so the walk above
  // misses it. Every text that is on top where it is drawn is checked too.
  // As in the walk, text of a disabled control is exempt (WCAG 1.4.3), and
  // so is text of a hidden or invisible node.
  bool exempt(RenderObject box) {
    SemanticsNode? node;
    for (RenderObject? o = box; o != null && node == null; o = o.parent) {
      node = o.debugSemantics;
    }
    for (; node != null; node = node.parent) {
      if (node.isInvisible ||
          node.flagsCollection.isHidden ||
          node.flagsCollection.isEnabled == ui.Tristate.isFalse) {
        return true;
      }
    }
    return false;
  }

  for (final e in find
      .byWidgetPredicate((w) => w is Text || w is RichText)
      .hitTestable()
      .evaluate()) {
    // An Icon is drawn as a one-glyph RichText; icons are non-text
    // (WCAG 1.4.11) and not measured here.
    if (e.findAncestorWidgetOfExactType<Icon>() != null) continue;
    final box = e.renderObject;
    if (box != null && !exempt(box)) check(e);
  }
  return findings;
}

void main() {
  WidgetHive.register();
  testWidgets('text contrast of every screen', (tester) async {
    await tester.runAsync(_loadFonts);
    // Tests draw a solid black outline instead of each shadow; real shadows
    // keep the pictures (and the colors around text) as on a phone.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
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
          final colors = await _colorFindings(tester);
          final open = colors.where((c) => !c.containsKey('coveredBy'));
          results[name] = {
            'passed': open.isEmpty,
            if (open.isEmpty && colors.isNotEmpty)
              'onlyUnderFloatingButton': true,
            if (colors.isNotEmpty) 'colors': colors,
            'guideline': evaluation.passed,
            if (!evaluation.passed) 'findings': found,
            if (!evaluation.passed && found.isEmpty)
              'reason': (evaluation.reason ?? '').split('\n').take(4).join(' '),
          };
          // Pictures of every screen with a finding of either kind, so a
          // person can judge which measure is right.
          if ((colors.isNotEmpty || !evaluation.passed) &&
              shotsDir.isNotEmpty) {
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
    // Restored here, not only in the tear-down: the framework checks the
    // painting debug flags before tear-downs run.
    debugDisableShadows = true;
    File('build/contrast_audit.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(report));
    for (final entry in report.entries) {
      final r = entry.value.values.cast<Map>();
      stdout.writeln('${entry.key}: screens ${r.length}, '
          'colors passed ${r.where((x) => x['passed'] == true).length} '
          '(of which only text under a floating button '
          '${r.where((x) => x['onlyUnderFloatingButton'] == true).length}), '
          'guideline passed ${r.where((x) => x['guideline'] == true).length}, '
          'errors ${r.where((x) => x.containsKey('error')).length}');
    }
  }, skip: only.isEmpty, timeout: const Timeout(Duration(minutes: 90)));
}
