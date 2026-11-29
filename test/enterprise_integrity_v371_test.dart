import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_csv.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_domain_rules.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_clipboard_import.dart';

void main() {
  test('domain rules reject invalid numeric fields by module', () {
    expect(
        EnterpriseDomainRules.validate(
            'section_19_item_03', {'weekly_minutes': '10081'}),
        isNotEmpty);
    expect(
        EnterpriseDomainRules.validate(
            'section_19_item_03', {'weekly_minutes': '120'}),
        isEmpty);
    expect(
        EnterpriseDomainRules.validate('section_22_item_02',
            {'correct_rate': '101', 'cohort_size': '2.5'}),
        hasLength(2));
    expect(
        EnterpriseDomainRules.validate('section_21_item_02',
            {'min': '10', 'max': '4', 'default': '7', 'step': '-1'}),
        isNotEmpty);
    expect(
        EnterpriseDomainRules.validate('section_21_item_02',
            {'min': '0', 'max': '10', 'default': '5', 'step': '1'}),
        isEmpty);
  });

  test('CSV text fields cannot trigger common spreadsheet formulas', () {
    expect(EnterpriseCsv.cell('=1+2'), '"\'=1+2"');
    expect(EnterpriseCsv.cell('   @SUM(1)'), '"\'   @SUM(1)"');
    expect(EnterpriseCsv.cell('Hello "World"'), '"Hello ""World"""');
    final csv = EnterpriseCsv.encode(fields: [
      'note'
    ], records: [
      {
        'id': 'r1',
        'title': 'Record',
        'status': 'draft',
        'updatedAt': '2026-11-15',
        'values': {'note': '+cmd'},
      }
    ]);
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv.contains("\"'+cmd\""), isTrue);
  });

  test('clipboard import cannot impersonate local review approval', () {
    final original = <String, dynamic>{
      'id': 'r1',
      'revision': 2,
      'status': 'accepted_local',
      'history': <Map<String, dynamic>>[]
    };
    final converted = EnterpriseClipboardImport.untrustedDraft(
        original, DateTime.utc(2026, 11, 15));
    expect(converted['status'], 'draft');
    expect(converted['revision'], 3);
    expect((converted['history'] as List).single['from'], 'accepted_local');
    expect(original['status'], 'accepted_local');
  });
}
