import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_bulk_fields.dart';

void main() {
  test('renames simultaneously and supports swaps', () {
    expect(
        TemplateBulkFields.rename('{{أ}} {{ب}} {{أ}}', {'أ': 'ب', 'ب': 'أ'},
            limit: 100),
        '{{ب}} {{أ}} {{ب}}');
  });
  test('rejects collisions including untouched fields', () {
    expect(
        () => TemplateBulkFields.rename('{{أ}} {{ب}}', {'أ': 'ب'}, limit: 100),
        throwsFormatException);
  });
  test('rejects unknown fields and unsafe names', () {
    expect(() => TemplateBulkFields.rename('{{أ}}', {'ب': 'ج'}, limit: 100),
        throwsFormatException);
    expect(() => TemplateBulkFields.rename('{{أ}}', {'أ': '{ج}'}, limit: 100),
        throwsFormatException);
  });
  test('rejects overflow without mutating source', () {
    expect(
        () => TemplateBulkFields.rename('{{أ}}', {'أ': 'عنوان طويل'}, limit: 5),
        throwsFormatException);
  });
}
