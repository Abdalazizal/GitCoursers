import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_edit_history.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/app/widgets/academy_search_text.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:flutter/material.dart';

List<Map<String, dynamic>> rows(String title) => [
      {'id': 'custom_1', 'title': title, 'children': []}
    ];
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late LocalStore store;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('shca205_');
    Hive.init(dir.path);
    store = LocalStore.fromBox(await Hive.openBox<String>('catalog205'));
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    dir.deleteSync(recursive: true);
  });
  test(
      'undo and redo survive a new repository instance; exact imported JSON retained',
      () async {
    final initial = const JsonEncoder.withIndent('  ').convert(rows('الأصل'));
    await store.write(SectionRepository.key, initial);
    final history = CatalogEditHistory(store);
    await history.save(rows('أول'), initial);
    await history.save(rows('ثان'), store.read(SectionRepository.key));
    final reopened = CatalogEditHistory(store);
    await reopened.move(store.read(SectionRepository.key), redo: false);
    await reopened.move(store.read(SectionRepository.key), redo: false);
    expect(store.read(SectionRepository.key), initial);
    expect(reopened.canRedo(initial), isTrue);
    await reopened.move(initial, redo: true);
    await reopened.move(store.read(SectionRepository.key), redo: true);
    expect(store.readRecords(SectionRepository.key).single['title'], 'ثان');
  });
  test('stale editor cannot overwrite or undo a separate change', () async {
    final first = jsonEncode(rows('الأصل'));
    await store.write(SectionRepository.key, first);
    final history = CatalogEditHistory(store);
    await history.save(rows('أول'), first);
    final old = store.read(SectionRepository.key);
    await store.write(SectionRepository.key, jsonEncode(rows('مستقل')));
    await expectLater(history.move(old, redo: false), throwsStateError);
    await expectLater(history.save(rows('تعديل'), old), throwsStateError);
    expect(store.readRecords(SectionRepository.key).single['title'], 'مستقل');
  });
  test('a new branch clears redo, does not affect content', () async {
    final initial = jsonEncode(rows('الأصل'));
    await store.write(SectionRepository.key, initial);
    await store.write('custom_content', 'untouched');
    final history = CatalogEditHistory(store);
    await history.save(rows('أول'), initial);
    await history.move(store.read(SectionRepository.key), redo: false);
    await history.save(rows('جديد'), initial);
    expect(history.canRedo(store.read(SectionRepository.key)), isFalse);
    expect(store.read('custom_content'), 'untouched');
  });
  test('Arabic search normalizes presentation only', () {
    // Taa marbuta folds to haa for search only; stored labels never change.
    expect(AcademySearchText.normalize('إِدَارَة  ٢٣'), 'اداره 23');
    expect(AcademySearchText.matches('ادارة البرامج 23', '23 ادارة'), isTrue);
    expect(AcademySearchText.matches('ادارة البرامج 23', 'الطلاب'), isFalse);
  });
  test('theme cache responds to direct palette changes', () {
    final a = Appearance(store);
    final old = a.theme(Brightness.light);
    expect(identical(old, a.theme(Brightness.light)), isTrue);
    a.seed = 0xFFB23F80;
    expect(identical(old, a.theme(Brightness.light)), isFalse);
    expect(a.theme(Brightness.dark).brightness, Brightness.dark);
    a.dispose();
  });
}
