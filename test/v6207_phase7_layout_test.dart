import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_app_bar.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_auto_hide_fab.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_flow.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_info_chip.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';
import 'package:smart_horizons_academy/core/security/academy_firebase.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/auth/auth_gate.dart';

/// Phase 7: the layout problems seen on phone screenshots.
void main() {
  Widget rtl(Widget child) => MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: child));

  Future<void> phone(WidgetTester tester,
      [Size size = const Size(360, 800)]) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  List<Widget> sevenActions(List<String> pressed) => [
        for (final name in [
          'بحث',
          'تصفية',
          'تصدير',
          'استيراد',
          'طباعة',
          'مشاركة',
          'إعدادات'
        ])
          IconButton(
              tooltip: name,
              onPressed: () => pressed.add(name),
              icon: const Icon(Icons.circle_outlined)),
      ];

  group('AcademyAppBar', () {
    testWidgets(
        'a phone keeps the title readable and moves extra icons to المزيد',
        (tester) async {
      await phone(tester);
      final pressed = <String>[];
      await tester.pumpWidget(rtl(Scaffold(
          appBar: AcademyAppBar(
              title: const Text('استوديو الملخصات والمعرفة'),
              actions: sevenActions(pressed)),
          body: const SizedBox())));
      final title = tester.getSize(find.text('استوديو الملخصات والمعرفة'));
      expect(title.width, greaterThan(150),
          reason: 'the title keeps about half the bar on a phone');
      expect(find.byTooltip('المزيد'), findsOneWidget);
      // 360 px leaves two slots: one action plus the menu button itself.
      expect(find.byTooltip('بحث'), findsOneWidget);
      expect(find.byType(IconButton), findsNWidgets(2));

      await tester.tap(find.byTooltip('المزيد'));
      await tester.pumpAndSettle();
      // Hidden actions are listed with their tooltip as the label.
      expect(find.text('إعدادات'), findsOneWidget);
      await tester.tap(find.text('إعدادات'));
      await tester.pumpAndSettle();
      expect(pressed, ['إعدادات']);
      expect(find.text('إعدادات'), findsNothing, reason: 'the menu closed');
    });

    testWidgets('a wide screen shows every action and no overflow menu',
        (tester) async {
      await phone(tester, const Size(1280, 800));
      await tester.pumpWidget(rtl(Scaffold(
          appBar: AcademyAppBar(
              title: const Text('العنوان'), actions: sevenActions([])),
          body: const SizedBox())));
      expect(find.byTooltip('المزيد'), findsNothing);
      expect(find.byType(IconButton), findsNWidgets(7));
    });

    test('one hidden action is not worth a menu; non-icon actions stay', () {
      IconButton icon(String t) =>
          IconButton(tooltip: t, onPressed: () {}, icon: const Icon(Icons.add));
      IconButton bare() =>
          IconButton(onPressed: () {}, icon: const Icon(Icons.add));
      // 360 px: two slots. Two fixed icons leave a single movable one,
      // which stays in the bar rather than behind a one-item menu.
      final one = [bare(), bare(), icon('أ')];
      expect(AcademyAppBar.split(one, 360).$2, isEmpty);
      expect(AcademyAppBar.split(one, 360).$1, one);
      final custom = const Text('مخصص');
      final (shown, hidden) = AcademyAppBar.split(
          [custom, icon('أ'), icon('ب'), icon('ج'), icon('د')], 360);
      expect(shown, contains(custom));
      expect(hidden.length, greaterThanOrEqualTo(2));
      // A toggle (isSelected) or an icon without a tooltip never hides.
      expect(
          AcademyAppBar.collapsible(IconButton(
              isSelected: true, onPressed: () {}, icon: const Icon(Icons.add))),
          isFalse);
      expect(
          AcademyAppBar.collapsible(
              IconButton(onPressed: () {}, icon: const Icon(Icons.add))),
          isFalse);
    });

    testWidgets('moved actions join the page ⋮ menu instead of a second menu',
        (tester) async {
      await phone(tester);
      final pressed = <String>[];
      final chosen = <String>[];
      await tester.pumpWidget(rtl(Scaffold(
          appBar: AcademyAppBar(title: const Text('السجلات'), actions: [
            ...sevenActions(pressed).take(5),
            PopupMenuButton<String>(
                tooltip: 'خيارات الصفحة',
                onSelected: chosen.add,
                itemBuilder: (_) => const [
                      PopupMenuItem(value: 'csv', child: Text('تصدير CSV')),
                    ]),
          ]),
          body: const SizedBox())));
      // One menu button only, carrying the page menu's own tooltip.
      expect(
          find.byWidgetPredicate((w) => w is PopupMenuButton), findsOneWidget);
      expect(find.byTooltip('المزيد'), findsNothing);

      await tester.tap(find.byTooltip('خيارات الصفحة'));
      await tester.pumpAndSettle();
      expect(find.text('طباعة'), findsOneWidget, reason: 'a moved action');
      expect(find.text('تصدير CSV'), findsOneWidget, reason: 'the page entry');
      await tester.tap(find.text('تصدير CSV'));
      await tester.pumpAndSettle();
      expect(chosen, ['csv'], reason: 'the page handler gets its own value');

      await tester.tap(find.byTooltip('خيارات الصفحة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('طباعة'));
      await tester.pumpAndSettle();
      expect(pressed, ['طباعة']);
      expect(chosen, ['csv'], reason: 'a moved action is not a page value');
    });

    testWidgets('a long title steps down to 15 before it is cut; short stays',
        (tester) async {
      await phone(tester);
      const long = 'سجل إفادات إكمال الدورات والبرامج التدريبية في الأقسام';
      await tester.pumpWidget(rtl(Scaffold(
          appBar: AcademyAppBar(title: const Text(long), actions: const []),
          body: const SizedBox())));
      final cut = tester.widget<Text>(find.text(long));
      expect(cut.style?.fontSize, 15);
      expect(cut.maxLines, 1);
      expect(cut.overflow, TextOverflow.ellipsis);

      const short = 'المهام';
      await tester.pumpWidget(rtl(Scaffold(
          appBar: AcademyAppBar(title: const Text(short), actions: const []),
          body: const SizedBox())));
      expect(tester.widget<Text>(find.text(short)).style?.fontSize, isNull,
          reason: 'a title that fits keeps the bar style untouched');
    });
  });

  group('HorizonFlow', () {
    testWidgets('buttons of different label lengths get equal cells, RTL first',
        (tester) async {
      await phone(tester, const Size(380, 800));
      const labels = ['حفظ', 'تصدير الملف كاملًا', 'حذف', 'مشاركة'];
      await tester.pumpWidget(rtl(Scaffold(
          body: Padding(
              padding: const EdgeInsets.all(10),
              child: HorizonFlow(children: [
                for (final l in labels)
                  OutlinedButton(onPressed: () {}, child: Text(l)),
              ])))));
      final rects = [
        for (final l in labels)
          tester.getRect(find.ancestor(
              of: find.text(l), matching: find.byType(OutlinedButton)))
      ];
      final widths = rects.map((r) => r.width.roundToDouble()).toSet();
      expect(widths.length, 1, reason: 'every cell has the same width');
      // RTL: the first child starts at the right edge.
      expect(rects.first.right, closeTo(370, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('two buttons on a wide screen keep a normal size',
        (tester) async {
      await phone(tester, const Size(1200, 800));
      await tester.pumpWidget(rtl(Scaffold(
          body: HorizonFlow(children: [
        FilledButton(onPressed: () {}, child: const Text('حفظ')),
        OutlinedButton(onPressed: () {}, child: const Text('إلغاء')),
      ]))));
      final w = tester.getSize(find.byType(FilledButton)).width;
      expect(w, lessThanOrEqualTo(320));
    });
  });

  testWidgets('the floating button steps aside while scrolling down',
      (tester) async {
    await phone(tester);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            floatingActionButton: autoHideFab(FloatingActionButton(
                onPressed: () {}, child: const Icon(Icons.add))),
            body: ListView(children: [
              for (var i = 0; i < 80; i++) ListTile(title: Text('سطر $i'))
            ]))));
    double opacity() => tester
        .widget<AnimatedOpacity>(find.descendant(
            of: find.byType(HorizonAutoHideFab),
            matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(opacity(), 1);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(opacity(), 0);
    await tester.drag(find.byType(ListView), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    expect(autoHideFab(null), isNull);
  });

  testWidgets('an info chip keeps its plain text and can open records',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(rtl(Scaffold(
        body: HorizonFlow(children: [
      const HorizonInfoChip(label: Text('السجلات: 3')),
      HorizonInfoChip(
          label: const Text('مسارات منشورة: 2'), onPressed: () => opened++),
    ]))));
    expect(find.text('السجلات: 3'), findsOneWidget);
    await tester.tap(find.text('مسارات منشورة: 2'));
    expect(opened, 1);
    expect(HorizonInfoChip.split('السجلات: 3'), ('السجلات:', ' 3'));
  });

  testWidgets('the inline empty message is plain text and safe in a Row',
      (tester) async {
    await tester.pumpWidget(rtl(const Scaffold(
        body: Column(children: [
      HorizonInlineEmpty('لا توجد بيانات للرسم بعد'),
      // Unbounded width must not throw.
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [HorizonInlineEmpty('لا توجد سجلات بعد')])),
    ]))));
    expect(find.text('لا توجد بيانات للرسم بعد'), findsOneWidget);
    expect(find.text('لا توجد سجلات بعد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('desktop data lives in the app data folder; phones keep their place',
      () {
    // Linux finds Documents through xdg-user-dir, absent on many systems:
    // the Linux build could not start there. Phones and the web keep
    // Hive's default folder, so data already on a device stays reachable.
    for (final p in [
      TargetPlatform.linux,
      TargetPlatform.windows,
      TargetPlatform.macOS
    ]) {
      expect(LocalStore.desktopStorage(p), isTrue, reason: '$p');
    }
    for (final p in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.fuchsia
    ]) {
      expect(LocalStore.desktopStorage(p), isFalse, reason: '$p');
    }
  });

  group('sign in without a working accounts service', () {
    test('this test build carries no Firebase configuration', () {
      expect(academyFirebaseConfigured, isFalse);
    });

    testWidgets('a build without configuration explains it, hides the form',
        (tester) async {
      var guest = 0, retry = 0;
      await tester.pumpWidget(MaterialApp(
          home: SignInScreen(
              cloudAvailable: false,
              notConfigured: true,
              onGuest: () => guest++,
              onRetry: () => retry++)));
      expect(find.text('الحسابات غير مفعّلة في هذه النسخة'), findsOneWidget);
      expect(find.byType(TextField), findsNothing,
          reason: 'no form that cannot work');
      expect(find.text('إعادة الاتصال'), findsNothing,
          reason: 'retrying cannot help without configuration');
      expect(find.textContaining('FirebaseOptions'), findsNothing);
      await tester.ensureVisible(find.text('متابعة محلية دون حساب'));
      await tester.tap(find.text('متابعة محلية دون حساب'));
      expect(guest, 1);
      expect(retry, 0);
    });

    testWidgets('Linux says accounts are not available there yet',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          home: SignInScreen(
              cloudAvailable: false,
              notConfigured: true,
              unsupportedPlatform: true,
              onGuest: () {},
              onRetry: () {})));
      expect(find.text('الحسابات غير متاحة على لينكس بعد'), findsOneWidget);
      expect(find.text('إعادة الاتصال'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    test('start-up fails fast and clearly instead of a native stack trace',
        () async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(academyAccountsPlatformSupported, isFalse);
      await expectLater(initializeAcademyFirebase(), throwsUnsupportedError);
      for (final p in [TargetPlatform.android, TargetPlatform.windows]) {
        debugDefaultTargetPlatformOverride = p;
        expect(academyAccountsPlatformSupported, isTrue);
        await expectLater(initializeAcademyFirebase(), throwsStateError,
            reason: '$p without configuration');
      }
    });

    testWidgets('an offline configured build offers to reconnect',
        (tester) async {
      var retry = 0;
      await tester.pumpWidget(MaterialApp(
          home: SignInScreen(
              cloudAvailable: false, onGuest: () {}, onRetry: () => retry++)));
      expect(find.text('تعذّر الوصول إلى خدمة الحسابات'), findsOneWidget);
      await tester.ensureVisible(find.text('إعادة الاتصال'));
      await tester.tap(find.text('إعادة الاتصال'));
      expect(retry, 1);
    });

    testWidgets('while connecting it says so instead of showing an error',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: SignInScreen(cloudAvailable: false, connecting: true)));
      expect(find.text('جارٍ تجهيز خدمة الحسابات…'), findsOneWidget);
      expect(find.text('تعذّر الوصول إلى خدمة الحسابات'), findsNothing);
    });
  });
}
