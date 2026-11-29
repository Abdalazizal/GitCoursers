import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_portfolio.dart';

void main() {
  test('counts descendants including nested lesson and skill', () {
    final rows = <Map<String, dynamic>>[
      {'id': 'a', 'title': 'A', 'type': 'field'},
      {
        'id': 'b',
        'title': 'B',
        'type': 'discipline',
        'parentId': 'a',
        'status': 'published'
      },
      {
        'id': 'c',
        'title': 'C',
        'type': 'lesson',
        'parentId': 'b',
        'status': 'draft',
        'outcome': ''
      },
      {
        'id': 'd',
        'title': 'D',
        'type': 'skill',
        'parentId': 'c',
        'status': 'published',
        'outcome': 'skill'
      },
    ];
    final report = AcademyDomainPortfolio.summarize(rows);
    expect(report.single['active'], 3);
    expect(report.single['lessons'], 1);
    expect(report.single['skills'], 1);
    expect(report.single['withoutOutcome'], 1);
  });
  test('cycle in malformed input cannot hang', () {
    final report = AcademyDomainPortfolio.summarize([
      {'id': 'a', 'title': 'A', 'type': 'field'},
      {'id': 'b', 'type': 'lesson', 'parentId': 'c'},
      {'id': 'c', 'type': 'lesson', 'parentId': 'b'},
    ]);
    expect(report.single['active'], 0);
  });
  test('CSV escapes quotes and spreadsheet formulas', () {
    final csv = AcademyDomainPortfolio.csv([
      {'id': 'a', 'title': '=SUM(1,2) "bad"'}
    ]);
    expect(csv, contains("'=SUM"));
    expect(csv, contains('""bad""'));
  });
}
