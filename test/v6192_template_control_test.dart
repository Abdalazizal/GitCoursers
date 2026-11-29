import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_layout.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_layout_history.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_inspection.dart';

void main() {
  test('draft snapshots are immutable and undo redo preserves order', () {
    final h = TemplateLayoutHistory(),
        blocks = [const TemplateLayoutBlock(1, 'a', 'first')];
    final a = TemplateLayoutSnapshot('original', blocks);
    h.record(a);
    blocks.add(const TemplateLayoutBlock(2, 'b', 'second'));
    final b = TemplateLayoutSnapshot('original', blocks);
    expect(h.undo(b)!.blocks.length, 1);
    expect(h.redo(a)!.blocks.map((x) => x.id), [1, 2]);
    expect(a.blocks.length, 1);
  });
  test('new action after undo clears redo and history is bounded', () {
    final h = TemplateLayoutHistory();
    for (var i = 0; i < 25; i++) {
      h.record(TemplateLayoutSnapshot('$i', []));
    }
    var n = 0;
    while (h.canUndo) {
      h.undo(TemplateLayoutSnapshot('current', []));
      n++;
    }
    expect(n, 20);
    h.record(TemplateLayoutSnapshot('new', []));
    expect(h.canRedo, false);
  });
  test('counts repeated placeholders and previews without changing source', () {
    const source = '{{اسم}} / {{ اسم }} / {{مادة}}';
    expect(TemplateFieldInspection.occurrences(source), {'اسم': 2, 'مادة': 1});
    final r =
        TemplateFieldInspection.preview(source, {'اسم': 'أحمد'}, limit: 100);
    expect(r.text, 'أحمد / أحمد / {{مادة}}');
    expect(r.missing, ['مادة']);
  });
  test('rejects unknown sample fields and oversized result', () {
    expect(
        () => TemplateFieldInspection.preview('{{a}}', {'other': 'x'},
            limit: 100),
        throwsFormatException);
    expect(
        () => TemplateFieldInspection.preview('{{a}}', {'a': 'too long'},
            limit: 3),
        throwsFormatException);
  });
}
