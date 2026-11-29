import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_schema_editor.dart';

void main() {
  test(
      'visual field upsert, ordering and deleting unused field are non-mutating',
      () {
    final original = <Map<String, dynamic>>[
      {
        'key': 'level',
        'label': 'المستوى',
        'type': 'choice',
        'options': ['أ', 'ب']
      },
    ];
    final added = AcademyDomainSchemaEditor.upsert(original, {
      'key': 'credits',
      'label': 'ساعات',
      'type': 'number',
      'min': 0,
      'max': 9
    });
    expect(original.length, 1);
    expect(added.length, 2);
    final moved = AcademyDomainSchemaEditor.move(added, 1, 0);
    expect(moved.first['key'], 'credits');
    final changed = AcademyDomainSchemaEditor.upsert(moved,
        {'key': 'credits', 'label': 'عدد الساعات', 'type': 'number', 'min': 1},
        index: 0);
    expect(changed.first['label'], 'عدد الساعات');
    expect(AcademyDomainSchemaEditor.remove(changed, 0, const []).length, 1);
    expect(
        AcademyDomainSchemaEditor.decode(
                AcademyDomainSchemaEditor.encode(changed))
            .length,
        2);
  });

  test('schema changes are refused when existing domain values would be lost',
      () {
    final fields = <Map<String, dynamic>>[
      {
        'key': 'level',
        'label': 'المستوى',
        'type': 'choice',
        'options': ['أساسي', 'متقدم']
      },
    ];
    final nodes = <Map<String, dynamic>>[
      {
        'id': 'field_a',
        'type': 'field',
        'customFields': {'level': 'متقدم'}
      },
    ];
    expect(() => AcademyDomainSchemaEditor.remove(fields, 0, nodes),
        throwsFormatException);
    final replaced = AcademyDomainSchemaEditor.upsert(
        fields,
        {
          'key': 'level',
          'label': 'المستوى',
          'type': 'choice',
          'options': ['أساسي']
        },
        index: 0);
    expect(AcademyDomainSchemaEditor.impactIssues(replaced, nodes),
        contains('field_a:level:invalid_type_or_value'));
    expect(AcademyDomainSchemaEditor.impactIssues(fields, nodes), isEmpty);
  });

  test('invalid duplicate keys, options and numerical ranges cannot be added',
      () {
    final fields = <Map<String, dynamic>>[
      {'key': 'x', 'label': 'الأول', 'type': 'text'},
    ];
    expect(
        () => AcademyDomainSchemaEditor.upsert(
            fields, {'key': 'x', 'label': 'الثاني', 'type': 'text'}),
        throwsFormatException);
    expect(
        () => AcademyDomainSchemaEditor.upsert(fields,
            {'key': 'y', 'label': 'اختيار', 'type': 'choice', 'options': []}),
        throwsFormatException);
    expect(
        () => AcademyDomainSchemaEditor.upsert(fields,
            {'key': 'z', 'label': 'مدى', 'type': 'number', 'min': 9, 'max': 2}),
        throwsFormatException);
  });
}
