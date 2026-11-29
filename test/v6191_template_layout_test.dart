import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_layout.dart';

void main() {
  test('appended sections preserve the original exactly and follow order', () {
    const original = '\n# أصل\n\n';
    const a = TemplateLayoutBlock(1, 'أ', '## أول'),
        b = TemplateLayoutBlock(2, 'ب', '## ثان');
    expect(TemplateLayout.compose(original, [b, a], limit: 1000),
        '$original\n\n## ثان\n\n## أول');
    expect(TemplateLayout.compose(original, [], limit: 1000), original);
  });
  test('duplicate section IDs and oversized composition rejected', () {
    const a = TemplateLayoutBlock(1, 'أ', '## أول');
    expect(() => TemplateLayout.compose('', [a, a], limit: 1000),
        throwsFormatException);
    expect(
        () => TemplateLayout.compose('', [a], limit: 1), throwsFormatException);
  });
  test('rename is exact, updates duplicates, preserves other fields', () {
    expect(
        TemplateLayout.rename('{{اسم}} {{ اسم }} {{اسم آخر}}', 'اسم', 'العنوان',
            limit: 1000),
        '{{العنوان}} {{العنوان}} {{اسم آخر}}');
    expect(
        () =>
            TemplateLayout.rename('{{اسم}} {{آخر}}', 'اسم', 'آخر', limit: 1000),
        throwsFormatException);
    expect(() => TemplateLayout.rename('{{اسم}}', 'اسم', '{حق}', limit: 1000),
        throwsFormatException);
  });
}
