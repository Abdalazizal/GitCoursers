import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_resources.dart';

Map<String, dynamic> node(String id, String type, String title,
    {String status = 'draft', String? translationEn}) {
  final base = AcademyCurriculum.create(
      id: id, type: type, title: title, now: DateTime.utc(2026, 11, 1));
  return {
    ...base,
    'status': status,
    if (translationEn != null) 'translations': {'en': translationEn}
  };
}

void main() {
  test(
      'resources parse one entry per line, with an optional reference after a bar',
      () {
    final rows = AcademyResources.parse(
        'مقدمة | ملف intro.pdf\n\n  كتاب بلا مرجع  \n | بلا عنوان');
    expect(rows, [
      {'title': 'مقدمة', 'ref': 'ملف intro.pdf'},
      {'title': 'كتاب بلا مرجع', 'ref': ''},
    ]);
  });

  test('formatting turns entries back into editable lines', () {
    expect(
        AcademyResources.format([
          {'title': 'مقدمة', 'ref': 'intro.pdf'},
          {'title': 'كتاب', 'ref': ''}
        ]),
        'مقدمة | intro.pdf\nكتاب');
  });

  test('a malformed resource list is reported by validation', () {
    final bad = {
      ...node('C', 'course', 'دورة'),
      'resources': [
        {'title': ''},
        'نص'
      ]
    };
    expect(
        AcademyCurriculum.validateNodes([bad]), contains('موارد غير صالحة: C'));
  });

  test('publishing records the revision number and the publication time', () {
    final approved = {...node('T', 'track', 'مسار'), 'status': 'approved'};
    final published = AcademyCurriculum.changeState(approved, 'published',
        now: DateTime.utc(2026, 11, 16), revision: 3);
    expect(published['status'], 'published');
    expect(published['publishedRevision'], 3);
    expect(published['publishedAt'], '2026-11-16T00:00:00.000Z');
  });

  test('returning a published item to review keeps the last revision number',
      () {
    final published = {
      ...node('T', 'track', 'مسار'),
      'status': 'published',
      'publishedRevision': 3
    };
    final back =
        AcademyCurriculum.changeState(published, 'approved', revision: 9);
    expect(back.containsKey('publishedRevision'), isTrue);
    expect(back['publishedRevision'], 3);
  });

  test('the language filter separates translated and untranslated items', () {
    final nodes = [
      node('a', 'field', 'شبكات',
          status: 'published', translationEn: 'Networks'),
      node('b', 'field', 'أمن', status: 'published'),
    ];
    final translated =
        AcademyCurriculum.filter(nodes, editor: true, language: 'translated');
    expect(translated.map((n) => n['id']).toList(), ['a']);
    final untranslated =
        AcademyCurriculum.filter(nodes, editor: true, language: 'untranslated');
    expect(untranslated.map((n) => n['id']).toList(), ['b']);
    expect(AcademyCurriculum.filter(nodes, editor: true).length, 2);
  });
}
