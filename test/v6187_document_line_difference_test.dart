import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_line_difference.dart';

void main() {
  test('compares Arabic lines preserving shared edges and both variants', () {
    final d = DocumentLineDifference.compare(
        'عنوان\nقديم\nخاتمة', 'عنوان\nجديد\nخاتمة');
    expect(d.commonPrefix, 1);
    expect(d.commonSuffix, 1);
    expect(d.changes.map((c) => c.kind), ['cloud', 'local']);
    expect(d.changes.map((c) => c.text), ['قديم', 'جديد']);
  });
  test('identical document has no differences', () {
    expect(DocumentLineDifference.compare('أ\nب', 'أ\nب').changes, isEmpty);
  });
  test('large changed region is bounded', () {
    final a = List.generate(500, (i) => 'قديم $i').join('\n');
    final b = List.generate(500, (i) => 'جديد $i').join('\n');
    final d = DocumentLineDifference.compare(a, b);
    expect(d.truncated, true);
    expect(d.changes.length, 160);
  });
}
