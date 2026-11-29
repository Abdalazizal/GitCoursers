import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/delivery/module_batches.dart';

void main() {
  test('تسع دفعات من 30 معرفاً ثابتاً دون حذف أو ازدواج', () {
    expect(ModuleBatches.orderedIds.length, 270);
    expect(ModuleBatches.orderedIds.toSet().length, 270);
    expect(ModuleBatches.batchCount, 9);
    for (var i = 1; i <= 9; i++) {
      final ids = ModuleBatches.idsIn(i);
      expect(ids.length, 30);
      expect(ids.toSet().length, 30);
      expect(ids.every((id) => ModuleBatches.numberFor(id) == i), isTrue);
    }
    expect(ModuleBatches.idsIn(1).first, 'section_01_item_01');
    expect(ModuleBatches.idsIn(1).last, 'section_04_item_03');
    expect(ModuleBatches.idsIn(2).first, 'section_04_item_04');
    expect(ModuleBatches.numberFor('unknown'), 0);
    expect(() => ModuleBatches.idsIn(0), throwsRangeError);
    expect(() => ModuleBatches.idsIn(10), throwsRangeError);
  });

  test('عدد حالات التدقيق مستقل عن اعتماد تشغيل التطبيق', () {
    final progress = ModuleBatches.counts(1, [
      {'id': 'section_01_item_01', 'status': 'in_progress'},
      {'id': 'section_01_item_02', 'status': 'ready_for_review'},
      {'id': 'section_01_item_03', 'status': 'user_verified'},
      {'id': 'section_04_item_04', 'status': 'user_verified'},
    ]);
    expect(progress['total'], 30);
    expect(progress['in_progress'], 1);
    expect(progress['ready_for_review'], 1);
    expect(progress['user_verified'], 1);
    expect(progress['not_started'], 27);
    final complete = ModuleBatches.compareCatalog(ModuleBatches.orderedIds);
    expect(complete['missing'], isEmpty);
    expect(complete['extra'], isEmpty);
    final damaged =
        ModuleBatches.compareCatalog(['section_01_item_01', 'new_item']);
    expect(damaged['missing']!.length, 269);
    expect(damaged['extra'], ['new_item']);
  });
}
