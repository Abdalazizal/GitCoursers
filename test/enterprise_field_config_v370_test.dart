import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_field_config.dart';

void main() {
  final schema = <Map<String, dynamic>>[
    {'key': 'record_id', 'label': 'Record id', 'type': 'text'},
    {'key': 'description', 'label': 'Description', 'type': 'text'},
  ];

  test('custom labels, required values and field order do not mutate schema',
      () {
    final result = EnterpriseFieldConfig.effective(schema, [
      {
        'id': 'description',
        'label': 'وصف تفصيلي',
        'visible': true,
        'required': true,
        'order': 0
      },
      {
        'id': 'record_id',
        'label': 'المعرف',
        'visible': false,
        'required': false,
        'order': 1
      },
    ]);
    expect(result.first['key'], 'description');
    expect(result.first['required'], true);
    expect(result.first['label'], 'وصف تفصيلي');
    expect(schema.first['label'], 'Record id');
    expect(
        EnterpriseFieldConfig.validateSettings(
            schema, EnterpriseFieldConfig.encode(result)),
        isEmpty);
  });

  test('invalid duplicate keys, hidden required fields are rejected', () {
    final problems = EnterpriseFieldConfig.validateSettings(schema, [
      {
        'id': 'record_id',
        'label': 'مكرر',
        'visible': true,
        'required': false,
        'order': 0
      },
      {
        'id': 'record_id',
        'label': 'مكرر',
        'visible': false,
        'required': true,
        'order': 1
      },
    ]);
    expect(problems, isNotEmpty);
  });

  test('unknown keys are discarded from effective view', () {
    final result = EnterpriseFieldConfig.effective(schema, [
      {
        'id': 'fake_sensitive_key',
        'label': 'حقل غير موجود',
        'order': 0,
        'visible': true,
        'required': false
      },
    ]);
    expect(result.length, 2);
    expect(result.any((f) => f['key'] == 'fake_sensitive_key'), isFalse);
  });
}
