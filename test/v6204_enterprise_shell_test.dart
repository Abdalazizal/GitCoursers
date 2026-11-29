import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';
import 'package:smart_horizons_academy/features/auth/auth_gate.dart';
import 'package:smart_horizons_academy/features/home/navigation/home_navigation_policy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('focus is scoped to a non-home section and may be disabled', () {
    expect(
        HomeNavigationPolicy.shouldFocus(
            enabled: true, selectedId: 'other', homeId: 'home'),
        isTrue);
    expect(
        HomeNavigationPolicy.shouldFocus(
            enabled: true, selectedId: 'home', homeId: 'home'),
        isFalse);
    expect(
        HomeNavigationPolicy.shouldFocus(
            enabled: false, selectedId: 'other', homeId: 'home'),
        isFalse);
  });
  test('academic application mode respects the parent palette', () {
    final theme = ThemeData.dark().copyWith(
        extensions: const [InstitutionVisualTheme('application', 18)]);
    expect(identical(AcademyProgramVisualIdentity.theme(theme), theme), isTrue);
    expect(AcademyProgramVisualIdentity.backgroundFor(theme).colors.first,
        theme.scaffoldBackgroundColor);
  });
  test('portable and raw appearance persist as a matched pair', () async {
    final dir = Directory.systemTemp.createTempSync('shca204_');
    try {
      Hive.init(dir.path);
      final store =
          LocalStore.fromBox(await Hive.openBox<String>('appearance204'));
      final a = Appearance(store);
      expect(a.activeDesignName, 'الآفاق الثلجي الشامل');
      await a.update(color: 0xFF3155D9);
      final raw = jsonDecode(store.read('appearance_v1')!) as Map;
      final backup = store.readRecords('home_theme_snapshot_v1').single;
      expect(raw['seed'], backup['seed']);
      expect(Appearance(store).seed, 0xFF3155D9);
      a.dispose();
      await store.close();
    } finally {
      await Hive.close();
      dir.deleteSync(recursive: true);
    }
  });
  test('catalog compare and set refuses a stale editor', () async {
    final dir = Directory.systemTemp.createTempSync('shca204_catalog_');
    try {
      Hive.init(dir.path);
      final store =
          LocalStore.fromBox(await Hive.openBox<String>('catalog204'));
      final repo = SectionRepository(store);
      final rows = <Map<String, dynamic>>[
        {'id': 'custom_1', 'title': 'قسم', 'children': []}
      ];
      await repo.saveIfUnchanged(rows, null);
      await expectLater(repo.saveIfUnchanged(rows, null), throwsStateError);
      await store.close();
    } finally {
      await Hive.close();
      dir.deleteSync(recursive: true);
    }
  });
  testWidgets('unavailable cloud stays at login until explicit guest action',
      (tester) async {
    bool guest = false;
    await tester.pumpWidget(MaterialApp(
        home:
            SignInScreen(cloudAvailable: false, onGuest: () => guest = true)));
    expect(guest, isFalse);
    await tester.ensureVisible(find.text('متابعة محلية دون حساب'));
    await tester.tap(find.text('متابعة محلية دون حساب'));
    expect(guest, isTrue);
  });
  testWidgets('large select filters and returns the selected actual value',
      (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AcademySelectField<int>(
                label: 'القسم',
                value: null,
                options: {for (var i = 0; i < 25; i++) i: 'قسم $i'},
                onChanged: (v) => selected = v))));
    await tester.tap(find.text('اختر من القائمة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'قسم 23');
    await tester.pumpAndSettle();
    // find.text also matches the search field's EditableText; tap the option.
    await tester
        .tap(find.byWidgetPredicate((w) => w is Text && w.data == 'قسم 23'));
    await tester.pumpAndSettle();
    expect(selected, 23);
  });
}
