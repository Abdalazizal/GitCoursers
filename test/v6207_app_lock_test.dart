import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/security/app_lock.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/security/app_lock_gate.dart';
import 'package:smart_horizons_academy/features/security/app_lock_screen.dart';

import 'support/widget_hive.dart';

class FakeAuthenticator implements DeviceAuthenticator {
  FakeAuthenticator(
      {this.result = true,
      this.supportValue =
          const DeviceAuthSupport(supported: true, fingerprint: true)});
  bool result;
  DeviceAuthSupport supportValue;
  int prompts = 0;
  @override
  Future<DeviceAuthSupport> support() async => supportValue;
  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return result;
  }
}

void main() {
  WidgetHive.register();

  group('AppLockSettings', () {
    final on = const AppLockSettings(enabled: true, lockAfterSeconds: 60);
    final t0 = DateTime(2026, 11, 29, 10);
    test('locks at a cold start only when enabled', () {
      expect(AppLockSettings.shouldLock(settings: on, coldStart: true, now: t0),
          isTrue);
      expect(
          AppLockSettings.shouldLock(
              settings: const AppLockSettings(), coldStart: true, now: t0),
          isFalse);
    });
    test('on resume, locks after the chosen delay', () {
      expect(
          AppLockSettings.shouldLock(
              settings: on,
              coldStart: false,
              backgroundedAt: t0,
              now: t0.add(const Duration(seconds: 59))),
          isFalse);
      expect(
          AppLockSettings.shouldLock(
              settings: on,
              coldStart: false,
              backgroundedAt: t0,
              now: t0.add(const Duration(seconds: 60))),
          isTrue);
      expect(
          AppLockSettings.shouldLock(settings: on, coldStart: false, now: t0),
          isFalse,
          reason: 'never backgrounded');
    });
  });

  Future<LocalStore> openStore(WidgetTester tester, String box,
      [AppLockSettings? settings]) async {
    final dir = WidgetHive.tempDir('app_lock_');
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      final store = LocalStore.fromBox(await Hive.openBox<String>(box));
      if (settings != null) await settings.save(store);
      return store;
    }))!;
  }

  testWidgets('damaged settings read as off, never as a lock-out',
      (tester) async {
    final store = await openStore(tester, 'lock_bad');
    await tester.runAsync(() => store.write(AppLockSettings.key, '{bad json'));
    expect(AppLockSettings.read(store).enabled, isFalse);
  });

  testWidgets('gate: disabled lock shows the app without touching the device',
      (tester) async {
    final store = await openStore(tester, 'lock_off');
    final auth = FakeAuthenticator();
    await tester.pumpWidget(MaterialApp(
        home: AppLockGate(
            store: store, authenticator: auth, child: const Text('التطبيق'))));
    await tester.pumpAndSettle();
    expect(find.text('التطبيق'), findsOneWidget);
    expect(auth.prompts, 0);
  });

  testWidgets(
      'gate: locked at start, failed check keeps it locked, success opens',
      (tester) async {
    final store = await openStore(
        tester, 'lock_on', const AppLockSettings(enabled: true));
    final auth = FakeAuthenticator(result: false);
    await tester.pumpWidget(MaterialApp(
        home: AppLockGate(
            store: store, authenticator: auth, child: const Text('التطبيق'))));
    await tester.pumpAndSettle();
    expect(auth.prompts, 1, reason: 'prompts automatically');
    expect(find.text('التطبيق مقفل'), findsOneWidget);
    expect(find.text('التطبيق'), findsNothing);

    auth.result = true;
    await tester.tap(find.text('فتح القفل'));
    await tester.pumpAndSettle();
    expect(find.text('التطبيق'), findsOneWidget);
  });

  testWidgets('gate: locks again on return after the delay', (tester) async {
    final store = await openStore(tester, 'lock_resume',
        const AppLockSettings(enabled: true, lockAfterSeconds: 60));
    final auth = FakeAuthenticator();
    var now = DateTime(2026, 11, 29, 10);
    await tester.pumpWidget(MaterialApp(
        home: AppLockGate(
            store: store,
            authenticator: auth,
            clock: () => now,
            child: const Text('التطبيق'))));
    await tester.pumpAndSettle();
    expect(find.text('التطبيق'), findsOneWidget);

    auth.result = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(seconds: 30));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('التطبيق'), findsOneWidget, reason: 'within the delay');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = now.add(const Duration(minutes: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('التطبيق مقفل'), findsOneWidget);
  });

  testWidgets(
      'gate: device without any screen lock lets the user continue '
      'and turns the lock off', (tester) async {
    final store = await openStore(
        tester, 'lock_unsupported', const AppLockSettings(enabled: true));
    final auth = FakeAuthenticator(supportValue: DeviceAuthSupport.none);
    await tester.pumpWidget(MaterialApp(
        home: AppLockGate(
            store: store, authenticator: auth, child: const Text('التطبيق'))));
    await tester.pumpAndSettle();
    expect(auth.prompts, 0);
    await tester.tap(find.text('المتابعة وإيقاف القفل على هذا الجهاز'));
    await settleStorage(tester);
    expect(find.text('التطبيق'), findsOneWidget);
    expect(AppLockSettings.read(store).enabled, isFalse);
  });

  testWidgets('settings: enabling requires passing the check', (tester) async {
    final store = await openStore(tester, 'lock_screen');
    final auth = FakeAuthenticator(result: false);
    await tester.pumpWidget(MaterialApp(
        home: AppLockScreen(
            store: store,
            focus: AppLockFocus.fingerprint,
            authenticator: auth,
            webOverride: false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('البصمة مسجلة على هذا الجهاز'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await settleStorage(tester);
    expect(find.text('لم يكتمل التحقق؛ لم يتغير شيء.'), findsOneWidget);
    expect(AppLockSettings.read(store).enabled, isFalse);

    auth.result = true;
    await tester.tap(find.byType(Switch));
    await settleStorage(tester);
    expect(AppLockSettings.read(store).enabled, isTrue);
  });

  testWidgets('settings: face entry on a device without face says so',
      (tester) async {
    final store = await openStore(tester, 'lock_face');
    await tester.pumpWidget(MaterialApp(
        home: AppLockScreen(
            store: store,
            focus: AppLockFocus.face,
            authenticator: FakeAuthenticator(),
            webOverride: false)));
    await tester.pumpAndSettle();
    expect(find.textContaining('التعرف على الوجه غير متاح'), findsOneWidget);
  });

  testWidgets('settings: the web build explains it is unavailable',
      (tester) async {
    final store = await openStore(tester, 'lock_web');
    await tester.pumpWidget(MaterialApp(
        home: AppLockScreen(
            store: store,
            authenticator: FakeAuthenticator(),
            webOverride: true)));
    await tester.pumpAndSettle();
    expect(find.text('غير متاح في نسخة الويب'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
  });
}
