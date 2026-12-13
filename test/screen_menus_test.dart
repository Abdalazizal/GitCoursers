// Opens the menus of every screen and checks their items.
//
// For each screen the smoke test can build (`v6207_screen_smoke_test.dart`),
// on a phone: every visible menu (popup menus, dropdowns, Material dropdown
// menus and the app's searchable selection dialogs) is opened in turn. The
// test checks that it shows at least one item, that every item has a visible
// label and a 48 dp tap height (Android guideline), and then chooses an item
// as a user would. Whatever that choice opens is closed again; the screen is
// reopened if it left. Any error Flutter reports fails the test, except the
// documented "cloud not configured" and "native plugin absent" cases.
// Results go to build/screen_menus.json.
//
// The button test (v6207_screen_interaction_test.dart) presses the buttons;
// this one looks inside the menus those buttons and fields open.
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/widgets/academy_dropdown.dart';
import 'package:smart_horizons_academy/app/widgets/academy_search_select_dialog.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

import 'support/widget_hive.dart';
import 'v6207_screen_interaction_test.dart' show CancelledPicker;
import 'v6207_screen_smoke_test.dart' as smoke;

const only = String.fromEnvironment('MENUS_ONLY');
const maxMenus = 8;

bool _insideAcademyField(Element e) {
  var inside = false;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if (w is AcademyDropdownFormField || w is AcademySelectField) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

/// Whether a generic field has a change callback. Read without the generic
/// type: through `DropdownButton<dynamic>` the read of a `DropdownButton<int>`
/// callback fails Dart's covariance check ("(int?) => void is not a subtype
/// of (dynamic) => void").
bool _changeable(Widget w) => (w as dynamic).onChanged != null;

/// Widgets that open a menu or a list of choices.
bool _menuTrigger(Element e) {
  final w = e.widget;
  if (w is PopupMenuButton) return w.enabled;
  if (w is DropdownMenu) return w.enabled;
  if (w is AcademySelectField) return w.enabled;
  if (w is AcademyDropdownFormField) return _changeable(w);
  if (w is DropdownButton) {
    return _changeable(w) && !_insideAcademyField(e);
  }
  return false;
}

/// The choices of whatever menu is open now, enabled or not. A menu may
/// rightly show only disabled choices (nothing to undo yet, a refresh while
/// the screen is still loading); it then has items but none to choose.
List<Element> _openItems() {
  final found = <Element>[
    ...find
        .byWidgetPredicate((w) => w is PopupMenuItem)
        .hitTestable()
        .evaluate(),
    ...find
        .byWidgetPredicate((w) =>
            w.runtimeType.toString().startsWith('_DropdownMenuItemButton'))
        .hitTestable()
        .evaluate(),
    ...find
        .byWidgetPredicate((w) => w is MenuItemButton)
        .hitTestable()
        .evaluate(),
    ...find
        .descendant(
            of: find.byWidgetPredicate((w) => w is AcademySearchSelectDialog),
            matching: find.byType(ListTile))
        .hitTestable()
        .evaluate(),
  ];
  return found;
}

bool _enabled(Element item) {
  final w = item.widget;
  if (w is PopupMenuItem) return w.enabled;
  if (w is MenuItemButton) return w.onPressed != null;
  if (w is ListTile) return w.enabled;
  return true;
}

bool _hasLabel(Element item) {
  var labelled = false;
  item.visitChildElements(_labelVisitor((found) => labelled = found));
  return labelled;
}

ElementVisitor _labelVisitor(void Function(bool) report) {
  void visit(Element e) {
    final w = e.widget;
    if ((w is Text &&
            (w.data ?? w.textSpan?.toPlainText() ?? '').trim().isNotEmpty) ||
        (w is RichText && w.text.toPlainText().trim().isNotEmpty) ||
        (w is Icon && (w.semanticLabel ?? '').isNotEmpty)) {
      report(true);
      return;
    }
    e.visitChildElements(visit);
  }

  return visit;
}

void main() {
  WidgetHive.register();
  FilePicker.platform = CancelledPicker();
  testWidgets('every menu of every screen opens, is labelled and selectable',
      (tester) async {
    final dir = WidgetHive.tempDir('screen_menus_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('menus'));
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
    var totalMenus = 0, totalItems = 0, totalChoices = 0, totalDisabled = 0;
    for (final entry in smoke.screens.entries
        .where((e) => only.isEmpty || only.split(',').contains(e.key))) {
      final errors = <String>[];
      final problems = <String>[];
      var menus = 0, items = 0, choices = 0, disabledOnly = 0;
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

      Future<void> backToScreen() async {
        navigator.currentState!.popUntil(
            (route) => route.settings.name == '/screen' || route.isFirst);
        await tester.pump(const Duration(milliseconds: 350));
        if (!screenOpen()) await openScreen();
      }

      try {
        await tester.pumpWidget(MaterialApp(
            navigatorKey: navigator,
            theme: appearance.theme(Brightness.light),
            home: const Scaffold(body: SizedBox.shrink())));
        await openScreen();
        for (var i = 0; i < maxMenus; i++) {
          final triggers = find
              .byElementPredicate(_menuTrigger, skipOffstage: true)
              .hitTestable()
              .evaluate()
              .toList();
          if (i >= triggers.length) break;
          final trigger = triggers[i];
          final name = trigger.widget.runtimeType.toString().split('<').first;
          await tester.tap(find.byElementPredicate((e) => e == trigger),
              warnIfMissed: false);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          final open = _openItems();
          menus++;
          if (open.isEmpty) {
            // A dropdown whose list is still empty (no saved records yet)
            // has nothing to show; anything else must list its choices.
            if (name != 'DropdownButton' &&
                name != 'AcademyDropdownFormField' &&
                name != 'AcademySelectField') {
              problems.add('$name #$i opened without items');
            }
            await backToScreen();
            continue;
          }
          items += open.length;
          for (final item in open) {
            final size =
                tester.getSize(find.byElementPredicate((e) => e == item));
            // 48 dp applies to what can be tapped; a disabled section
            // heading inside a menu (AcademyPremiumMenu.section) may be lower.
            if (_enabled(item) && size.height < 47.5) {
              problems.add('$name #$i item height ${size.height}');
            }
            if (!_hasLabel(item)) problems.add('$name #$i item without label');
          }
          // Choose an item the way a user would (the second one when there
          // is a choice, so the value changes).
          final enabled = open.where(_enabled).toList();
          if (enabled.isEmpty) {
            disabledOnly++;
            await backToScreen();
            continue;
          }
          final choice = enabled.length > 1 ? enabled[1] : enabled.first;
          await tester.tap(find.byElementPredicate((e) => e == choice),
              warnIfMissed: false);
          choices++;
          await settleStorage(tester, rounds: 3, settle: false);
          await backToScreen();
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
      totalMenus += menus;
      totalItems += items;
      totalChoices += choices;
      totalDisabled += disabledOnly;
      final kinds = {for (final e in errors) smoke.classify(e)};
      results[entry.key] = {
        'menus': menus,
        'items': items,
        'choices': choices,
        if (disabledOnly > 0) 'menusWithOnlyDisabledItems': disabledOnly,
        'status': errors.isEmpty && problems.isEmpty
            ? 'ok'
            : (problems.isEmpty &&
                    kinds.difference({'cloud', 'platform'}).isEmpty
                ? kinds.join('+')
                : 'fail'),
        if (problems.isNotEmpty) 'problems': problems.toSet().toList(),
        'errors':
            errors.map((e) => e.split('\n').first).toSet().take(4).toList(),
      };
    }
    FlutterError.onError = original;
    Directory('build').createSync(recursive: true);
    File(only.isEmpty
            ? 'build/screen_menus.json'
            : 'build/screen_menus_only.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert({
      'screens': results.length,
      'menus': totalMenus,
      'items': totalItems,
      'choices': totalChoices,
      'menusWithOnlyDisabledItems': totalDisabled,
      'results': results,
    }));
    stdout.writeln('menus: screens ${results.length}, menus $totalMenus, '
        'items $totalItems, choices $totalChoices, '
        'only-disabled $totalDisabled, failed '
        '${results.values.where((r) => r['status'] == 'fail').length}');
    final failed = results.entries
        .where((e) => e.value['status'] == 'fail')
        .map((e) =>
            '${e.key}: ${e.value['problems'] ?? ''} ${e.value['errors']}')
        .toList();
    expect(failed, isEmpty, reason: failed.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 40)));
}
