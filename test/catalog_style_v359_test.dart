import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_style.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';

void main() {
  test('section controls normalize unsafe imported values', () {
    final value = SectionStyle.normalize({
      'layout': 'bad',
      'density': 'compact',
      'cardStyle': 'tinted',
      'columns': 9,
      'secondaryColor': 'abcxyz',
    });
    expect(value['layout'], 'grid');
    expect(value['density'], 'compact');
    expect(value['cardStyle'], 'tinted');
    expect(value['columns'], 0);
    expect(value.containsKey('secondaryColor'), false);
  });

  test('responsive columns never exceed safe fit', () {
    expect(SectionStyle.effectiveColumns(320, 4), 1);
    expect(SectionStyle.effectiveColumns(610, 3), 2);
    expect(SectionStyle.effectiveColumns(1400, 4), 4);
  });

  test('catalog rejects invalid visual metadata and keeps valid values', () {
    final records = <Map<String, dynamic>>[
      {
        'id': 'a',
        'title': 'قسم',
        'color': '3155D9',
        'layout': 'grid',
        'density': 'airy',
        'columns': 2,
        'children': [
          {'id': 'b', 'title': 'فرعي', 'cardStyle': 'outlined'},
        ]
      },
    ];
    expect(SectionRepository.check(records), isEmpty);
    records.first['columns'] = 99;
    expect(SectionRepository.check(records), isNotEmpty);
  });
}
