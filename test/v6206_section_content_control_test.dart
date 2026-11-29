import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/catalog/section_record_ops.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/home/section_content_screen.dart';

import 'support/widget_hive.dart';

/// Axis 3 on the real screen: every action writes the stored records and the
/// operation log; undo restores the exact stored value.
void main() {
  WidgetHive.register();
  const key = 'section_content_section_12_section_12_item_01';
  const logKey = 'section_content_log_section_12_section_12_item_01';

  Future<LocalStore> open(
      WidgetTester tester, String box, List<Map<String, dynamic>> seed) async {
    await tester.binding.setSurfaceSize(const Size(1200, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('section_ctrl_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final s = LocalStore.fromBox(await Hive.openBox<String>(box));
      if (seed.isNotEmpty) await s.writeRecords(key, seed);
      return s;
    }))!;
    await tester.pumpWidget(MaterialApp(
        home: SectionContentScreen(
            store: store,
            sectionId: 'section_12',
            childId: 'section_12_item_01',
            title: 'المنتديات')));
    await tester.pumpAndSettle();
    return store;
  }

  Map<String, dynamic> rec(String id, String title) => {
        'id': id,
        'title': title,
        'body': '',
        'extra': '',
        'tags': '',
        'status': 'new',
        'priority': 2,
        'updatedAt': '2026-11-0$id'
      };

  Finder text(String t) =>
      find.byWidgetPredicate((w) => w is Text && w.data == t);

  testWidgets('add, bulk trash, undo, restore and purge with an audit log',
      (tester) async {
    final store = await open(
        tester, 'ctrl_a', [rec('1', 'موضوع أول'), rec('2', 'موضوع ثان')]);
    expect(text('موضوع أول'), findsOneWidget);

    // Add through the dialog.
    await tester.tap(find.text('إضافة').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(TextField))
            .first,
        'موضوع ثالث');
    await tester.tap(find.text('حفظ'));
    await settleStorage(tester);
    expect(text('موضوع ثالث'), findsOneWidget);
    expect(store.readRecords(key).length, 3);

    // Select all and move to the trash.
    await tester.tap(find.byTooltip('تحديد متعدد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد الكل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلى السلة'));
    await settleStorage(tester);
    expect(store.readRecords(key).where(SectionRecordOps.isTrashed).length, 3);
    expect(
        find.text('لا توجد سجلات مطابقة. اضغط إضافة للبدء.'), findsOneWidget);

    // Undo restores the exact stored value.
    await tester.tap(find.byTooltip('تراجع: نقل إلى السلة'));
    await settleStorage(tester);
    expect(store.readRecords(key).where(SectionRecordOps.isLive).length, 3);

    // Redo, then restore one from the trash view and purge the rest.
    await tester.tap(find.byTooltip('إعادة تطبيق: نقل إلى السلة'));
    await settleStorage(tester);
    await tester.tap(find.text('السلة (3)'));
    await tester.pumpAndSettle();
    // Selection mode stays on across views.
    expect(find.byTooltip('إنهاء التحديد'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('استعادة'));
    await settleStorage(tester);
    expect(store.readRecords(key).where(SectionRecordOps.isLive).length, 1);
    await tester.tap(find.text('تحديد الكل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف نهائي'));
    await settleStorage(tester);
    expect(store.readRecords(key).length, 1,
        reason: 'only trashed rows purged');

    final log = store.readRecords(logKey);
    expect(log.map((e) => e['action']).toList(),
        ['purge', 'restore', 'redo', 'undo', 'trash', 'add']);
  });

  testWidgets('duplicate and pin from the record menu', (tester) async {
    final store = await open(tester, 'ctrl_b', [rec('1', 'أ'), rec('2', 'ب')]);
    await tester.tap(find.byTooltip('إجراءات السجل').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تكرار السجل'));
    await settleStorage(tester);
    expect(
        store.readRecords(key).map((r) => r['title']), contains('نسخة من أ'));
    await tester.tap(find.byTooltip('إجراءات السجل').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تثبيت أعلى القائمة'));
    await settleStorage(tester);
    expect(store.readRecords(key).where(SectionRecordOps.isPinned).length, 1);
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
  });

  testWidgets('a concurrent change voids undo instead of overwriting it',
      (tester) async {
    final store = await open(tester, 'ctrl_c', [rec('1', 'أ')]);
    await tester.tap(find.byTooltip('إجراءات السجل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نقل إلى السلة'));
    await settleStorage(tester);
    // Another window writes the same key.
    await tester
        .runAsync(() => store.writeRecords(key, [rec('9', 'من نافذة أخرى')]));
    await tester.tap(find.byTooltip('تراجع: نقل إلى السلة'));
    await settleStorage(tester);
    expect(store.readRecords(key).single['title'], 'من نافذة أخرى');
  });
}
