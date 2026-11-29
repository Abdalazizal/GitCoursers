import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_extensions.dart';

void main() {
  final schema = <Map<String, dynamic>>[
    {
      'key': 'credits',
      'label': 'الساعات',
      'type': 'number',
      'required': true,
      'min': 1,
      'max': 12
    },
    {
      'key': 'level',
      'label': 'المستوى',
      'type': 'choice',
      'options': ['basic', 'advanced']
    },
  ];
  test('custom schema validates duplicate keys and choices', () {
    expect(AcademyDomainExtensions.schemaIssues(schema), isEmpty);
    expect(AcademyDomainExtensions.schemaIssues([...schema, schema.first]),
        contains('field_2_duplicate_key'));
    expect(
        AcademyDomainExtensions.valuesIssues(
            schema, {'credits': 0, 'level': 'other'}),
        containsAll(['credits:below_min', 'level:invalid_type_or_value']));
  });
  test('unknown dynamic fields are rejected', () {
    expect(
        AcademyDomainExtensions.valuesIssues(
            schema, {'credits': 3, 'extra': 1}),
        contains('extra:unknown_field'));
  });
  test('publication schedule is timezone-aware and end exclusive', () {
    final field = {
      'status': 'published',
      'visibleFrom': '2026-11-19T08:00:00+03:00',
      'visibleUntil': '2026-11-20T08:00:00+03:00'
    };
    expect(
        AcademyDomainExtensions.visibleAt(field, DateTime.utc(2026, 11, 19, 6)),
        isTrue);
    expect(
        AcademyDomainExtensions.visibleAt(field, DateTime.utc(2026, 11, 20, 5)),
        isFalse);
    expect(
        AcademyDomainExtensions.scheduleIssues(
            {'visibleFrom': '2026-11-19T08:00:00'}),
        contains('visibleFrom_timezone_required'));
  });
  test('import preview rejects duplicates without changing catalog', () {
    final original = <Map<String, dynamic>>[
      {'id': 'existing', 'type': 'field'}
    ];
    final result = AcademyDomainExtensions.importPreview('''{"domains":[
      {"id":"new","type":"field","title":"مجال جديد"},
      {"id":"new","type":"field","title":"مكرر"},
      {"id":"existing","type":"field","title":"موجود"}]}''', original);
    expect((result['accepted'] as List).length, 1);
    expect((result['rejected'] as List).length, 2);
    expect(original.length, 1);
  });
}
