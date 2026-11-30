// Presses the buttons of every screen (V6.207 phase 5).
//
// For each screen the smoke test can build (`v6207_screen_smoke_test.dart`),
// this opens it on a phone, then presses each visible button in turn: filled,
// outlined, text and icon buttons, floating action buttons and menus. After
// every press it waits for storage work, closes whatever the press opened
// (dialog, sheet, picker or page) and reopens the screen if the press left it
// (a Save that returns, for instance). Any error Flutter reports fails the
// test, except the documented "cloud not configured" and "native plugin
// absent in tests" cases. File pickers act as if the user cancelled.
// Results go to build/screen_interaction.json.
//
// It checks that pressing does not break anything; it does not check that
// each button does the right thing (the feature tests do that).
import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

import 'support/widget_hive.dart';
import 'v6207_screen_smoke_test.dart' as smoke;

const only = String.fromEnvironment('INTERACT_ONLY');
const maxPresses = 10;

/// Buttons that only leave the screen or close it: pressing them proves
/// nothing about the screen and is skipped.
bool _isExit(Widget w) =>
    w is BackButton ||
    w is CloseButton ||
    (w is IconButton &&
        const {'رجوع', 'إغلاق', 'Back', 'Close'}.contains(w.tooltip));

bool _pressable(Widget w) =>
    !_isExit(w) &&
    ((w is ButtonStyleButton && w.onPressed != null) ||
        (w is IconButton && w.onPressed != null) ||
        (w is FloatingActionButton && w.onPressed != null) ||
        (w is PopupMenuButton && w.enabled));

/// A file picker that behaves as if the user closed it without choosing:
/// screens must handle that path, and native pickers do not exist in tests.
class _CancelledPicker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles(
          {String? dialogTitle,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Function(FilePickerStatus)? onFileLoading,
          bool allowCompression = true,
          int compressionQuality = 30,
          bool allowMultiple = false,
          bool withData = false,
          bool withReadStream = false,
          bool lockParentWindow = false,
          bool readSequential = false}) async =>
      null;

  @override
  Future<String?> getDirectoryPath(
          {String? dialogTitle,
          bool lockParentWindow = false,
          String? initialDirectory}) async =>
      null;

  @override
  Future<String?> saveFile(
          {String? dialogTitle,
          String? fileName,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Uint8List? bytes,
          bool lockParentWindow = false}) async =>
      null;
}

void main() {
  WidgetHive.register();
  FilePicker.platform = _CancelledPicker();
  testWidgets('every visible button of every screen can be pressed',
      (tester) async {
    final dir = WidgetHive.tempDir('screen_interaction_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('interaction'));
    }))!;
    final appearance = Appearance(store);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final results = <String, Map<String, Object>>{};
    final original = FlutterError.onError;
    for (final entry in smoke.screens.entries
        .where((e) => only.isEmpty || only.split(',').contains(e.key))) {
      final errors = <String>[];
      var presses = 0;
      FlutterError.onError = (details) {
        final where = RegExp(r'lib/[\w/]+\.dart:\d+')
            .firstMatch(details.toString())
            ?.group(0);
        errors.add(
            '${details.exceptionAsString()}${where == null ? '' : ' @ $where'}');
      };
      final navigator = GlobalKey<NavigatorState>();
      Future<void> openScreen() async {
        navigator.currentState!.push(MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/screen'),
            builder: (_) => Directionality(
                textDirection: TextDirection.rtl,
                child: entry.value(store, appearance))));
        await settleStorage(tester, rounds: 3, settle: false);
      }

      bool screenOpen() {
        var open = false;
        navigator.currentState!.popUntil((route) {
          if (route.settings.name == '/screen') open = true;
          return true;
        });
        return open;
      }

      try {
        await tester.pumpWidget(MaterialApp(
            navigatorKey: navigator,
            theme: appearance.theme(Brightness.light),
            home: const Scaffold(body: SizedBox.shrink())));
        await openScreen();
        for (var i = 0; i < maxPresses; i++) {
          final candidates = find
              .byWidgetPredicate(_pressable, skipOffstage: true)
              .hitTestable()
              .evaluate()
              .toList();
          if (i >= candidates.length) break;
          await tester.tap(find.byWidget(candidates[i].widget).first,
              warnIfMissed: false);
          presses++;
          await settleStorage(tester, rounds: 3, settle: false);
          // Close what the press opened; reopen the screen if it left.
          navigator.currentState!.popUntil(
              (route) => route.settings.name == '/screen' || route.isFirst);
          await tester.pump(const Duration(milliseconds: 350));
          if (!screenOpen()) await openScreen();
        }
      } catch (e) {
        errors.add('$e');
      }
      final pending = tester.takeException();
      if (pending != null) errors.add('$pending');
      if (find.byType(ErrorWidget).evaluate().isNotEmpty) {
        errors.add('ErrorWidget shown');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await settleStorage(tester, rounds: 1, settle: false);
      tester.takeException();
      FlutterError.onError = original;
      final kinds = {for (final e in errors) smoke.classify(e)};
      results[entry.key] = {
        'presses': presses,
        'status': errors.isEmpty
            ? 'ok'
            : (kinds.difference({'cloud', 'platform'}).isEmpty
                ? kinds.join('+')
                : 'fail'),
        'errors':
            errors.map((e) => e.split('\n').first).toSet().take(4).toList(),
      };
    }
    FlutterError.onError = original;
    Directory('build').createSync(recursive: true);
    File(only.isEmpty
            ? 'build/screen_interaction.json'
            : 'build/screen_interaction_only.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(results));
    final failed = results.entries
        .where((e) => e.value['status'] == 'fail')
        .map((e) => '${e.key}: ${e.value['errors']}')
        .toList();
    expect(failed, isEmpty, reason: failed.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 40)));
}
