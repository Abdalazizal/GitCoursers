import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// Widget tests and Hive.
///
/// Hive performs real file I/O. A write started by app code inside a widget
/// test's fake-async zone only completes when that zone's microtasks are
/// flushed, so awaiting `Hive.close()` from a per-test `tearDown` (or even via
/// `tester.runAsync`) deadlocks and blocks the runner — the per-test timeout
/// cannot fire. Close Hive once, outside the fake zone, after every test in
/// the file, and only then delete the temporary directories.
class WidgetHive {
  WidgetHive._();
  static final _dirs = <Directory>[];
  static var _registered = false;

  /// Call from `main()` before declaring tests.
  static void register() {
    if (_registered) return;
    _registered = true;
    tearDownAll(() async {
      // A write left pending in a fake-async zone can never complete; the
      // test has already asserted on it, so bound the close in real time.
      await Future.any<void>(
          [Hive.close(), Future<void>.delayed(const Duration(seconds: 5))]);
      for (final dir in _dirs) {
        try {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        } on FileSystemException {
          // Still locked (Windows); the OS temp cleaner removes it later.
        }
      }
      _dirs.clear();
    });
  }

  /// A fresh temporary directory removed after the file's last test.
  static Directory tempDir(String prefix) {
    final dir = Directory.systemTemp.createTempSync(prefix);
    _dirs.add(dir);
    return dir;
  }
}

/// Lets chained storage writes started by the widget finish: each write needs
/// real time for its file I/O, then a pump to run its continuation in the
/// fake-async zone (which may start the next write).
///
/// Screens that show an indeterminate progress animation never "settle":
/// pass `settle: false` to finish with bounded frames instead.
Future<void> settleStorage(WidgetTester tester,
    {int rounds = 16, bool settle = true}) async {
  for (var i = 0; i < rounds; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    // Advance fake time too, so route transitions finish within the rounds:
    // dialogs return their result only after their closing animation
    // (horizonShowDialog / showSettledDialog), and the write that follows
    // must start while real I/O is still being pumped.
    await tester.pump(const Duration(milliseconds: 40));
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
}

/// Like [settleStorage], but keeps pumping real I/O until [done] holds,
/// within [maxRounds] rounds of [realStep] each (20 seconds by default).
///
/// For screens whose first load reads bundled assets: a fixed number of
/// rounds can end before the load does on a busy machine, and then the
/// final settle times out on the loading spinner.
Future<void> settleStorageUntil(WidgetTester tester, bool Function() done,
    {int maxRounds = 250,
    Duration realStep = const Duration(milliseconds: 80)}) async {
  for (var i = 0; i < maxRounds && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(realStep));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pumpAndSettle();
}

/// Per-test close for widget tests that reuse box names: settle pending
/// writes first (so nothing is stuck in the fake zone), then close in real
/// time with a bound.
Future<void> closeHiveInWidgetTest(WidgetTester tester,
    {bool settle = true}) async {
  await settleStorage(tester, rounds: 3, settle: settle);
  await tester.runAsync(() => Future.any<void>([
        Hive.close(),
        Future<void>.delayed(const Duration(seconds: 5)),
      ]));
}
