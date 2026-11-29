import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_domains.dart';
import 'package:smart_horizons_academy/core/academy/academy_translations.dart';

Map<String, dynamic> node(String id, String type, String title, DateTime at,
        {String? parentId}) =>
    AcademyCurriculum.create(
        id: id, type: type, title: title, parentId: parentId, now: at);

void main() {
  final t0 = DateTime.utc(2026, 11, 1);
  final t1 = DateTime.utc(2026, 11, 2);
  final t2 = DateTime.utc(2026, 11, 3);

  test(
      'translations keep only Arabic and English values of at most 180 characters',
      () {
    expect(AcademyTranslations.clean({'en': '  Networks ', 'fr': 'x', 'ar': 5}),
        {'en': 'Networks'});
    expect(AcademyTranslations.clean(null), isEmpty);
  });

  test(
      'display title falls back to the primary title when no translation exists',
      () {
    final field = {
      'title': 'شبكات',
      'translations': {'en': 'Networks'}
    };
    expect(AcademyTranslations.displayTitle(field, 'en'), 'Networks');
    expect(AcademyTranslations.displayTitle(field, 'ar'), 'شبكات');
    expect(AcademyTranslations.displayTitle(field, 'fr'), 'شبكات');
  });

  test('an empty English label removes the translation', () {
    expect(AcademyTranslations.withEnglish({'en': 'A'}, '   '), isEmpty);
    expect(AcademyTranslations.withEnglish(null, ' Networks '),
        {'en': 'Networks'});
  });

  test('a node with an unsupported translation fails validation', () {
    final bad = {
      ...node('f1', 'field', 'شبكات', t0),
      'translations': {'fr': 'x'}
    };
    expect(AcademyCurriculum.validateNodes([bad]),
        contains('ترجمة غير صالحة: f1'));
  });

  test('search normalisation removes diacritics and extra spaces', () {
    expect(AcademyCurriculum.normalizeText('  شَبَكات   الحاسوب '),
        'شبكات الحاسوب');
  });

  test('duplicate fields are grouped oldest first and other types are ignored',
      () {
    final nodes = [
      node('f1', 'field', 'شبكات  الحاسوب', t1),
      node('f2', 'field', 'شبكات الحاسوب', t0),
      node('f3', 'field', 'شَبَكات الحاسوب', t2),
      node('f4', 'field', 'أمن المعلومات', t0),
      node('d1', 'discipline', 'شبكات الحاسوب', t0, parentId: 'f1'),
    ];
    expect(AcademyDomains.duplicateGroups(nodes), [
      ['f2', 'f1', 'f3']
    ]);
  });

  test('merging keeps the oldest field, moves children and archives the rest',
      () {
    final nodes = [
      node('f2', 'field', 'شبكات الحاسوب', t0),
      node('f1', 'field', 'شبكات الحاسوب', t1),
      node('f3', 'field', 'شبكات الحاسوب', t2),
      node('d1', 'discipline', 'تخصص', t0, parentId: 'f1'),
    ];
    final result = AcademyDomains.mergeGroup(
        nodes: nodes, links: [], group: ['f2', 'f1', 'f3']);
    final byId = {for (final n in result.nodes) n['id']: n};
    expect(byId['f2']?['archived'], isFalse);
    expect(byId['f1']?['archived'], isTrue);
    expect(byId['f3']?['archived'], isTrue);
    expect(byId['d1']?['parentId'], 'f2');
    expect(AcademyCurriculum.validateAll(result.nodes, result.links), isEmpty);
  });

  test('merging refuses groups with different types or parents', () {
    final nodes = [
      node('f2', 'field', 'شبكات', t0),
      node('d1', 'discipline', 'شبكات', t0, parentId: 'f2'),
    ];
    expect(
        () => AcademyDomains.mergeGroup(
            nodes: nodes, links: [], group: ['f2', 'd1']),
        throwsFormatException);
  });
}
