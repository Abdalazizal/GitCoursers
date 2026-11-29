import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_import_service.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

void main() {
  test('import creates drafts and discards forged publication flags', () {
    final result = AcademyDomainImportService.prepare(
        '''{"domains":[{"id":"field_new","title":"الرياضيات","type":"field","status":"published","archived":true}]}''',
        [],
        []);
    expect(result['ready'], isTrue);
    final node = (result['accepted'] as List).single as Map<String, dynamic>;
    expect(node['status'], 'draft');
    expect(node['archived'], false);
    expect(AcademyCurriculum.validateNodes([node]), isEmpty);
  });
  test('duplicate title blocks entire import', () {
    final current =
        AcademyCurriculum.create(id: 'a', type: 'field', title: 'الرياضيات');
    final result = AcademyDomainImportService.prepare(
        '''{"domains":[{"id":"b","title":"الرياضيات","type":"field"}]}''',
        [current],
        []);
    expect(result['ready'], isFalse);
    expect((result['rejected'] as List), isNotEmpty);
  });
  test('mixed valid and invalid rows cannot commit as partial batch', () {
    final result = AcademyDomainImportService.prepare(
        '''{"domains":[{"id":"good","title":"علوم","type":"field"},{"id":"bad","type":"field"}]}''',
        [],
        []);
    expect(result['ready'], isFalse);
  });
  test('analytics includes archived and unowned fields', () {
    final a = AcademyCurriculum.create(id: 'a', type: 'field', title: 'أ');
    final b = AcademyCurriculum.create(id: 'b', type: 'field', title: 'ب')
      ..['archived'] = true;
    final metrics = AcademyDomainImportService.analytics([a, b]);
    expect(metrics['total'], 2);
    expect(metrics['archived'], 1);
    expect(metrics['withoutOwner'], 2);
  });
}
