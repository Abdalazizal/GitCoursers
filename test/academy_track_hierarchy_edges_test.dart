import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

/// Section 02 item 03 (المسارات): a track must sit under a discipline, and publishing
/// it requires its parent chain to be published first. Checked by hand against the rules.
Map<String, dynamic> n(String id, String type,
        {String? parentId, String status = 'draft'}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: id,
          parentId: parentId,
          now: DateTime.utc(2026, 11, 1)),
      'status': status
    };

void main() {
  test('a track under a discipline under a field is valid', () {
    final errors = AcademyCurriculum.validateNodes([
      n('f1', 'field'),
      n('d1', 'discipline', parentId: 'f1'),
      n('t1', 'track', parentId: 'd1'),
    ]);
    expect(errors, isEmpty);
  });

  test('a track directly under a field, or with no parent, is refused', () {
    final under = AcademyCurriculum.validateNodes([
      n('f1', 'field'),
      n('t2', 'track', parentId: 'f1'),
    ]);
    expect(under,
        contains('ارتباط أب غير صالح: t2 (يلزم discipline أو بديل مصرح)'));

    final orphan = AcademyCurriculum.validateNodes([
      n('f1', 'field'),
      n('t3', 'track'),
    ]);
    expect(orphan,
        contains('ارتباط أب غير صالح: t3 (يلزم discipline أو بديل مصرح)'));
  });

  test('a track cannot be published while its discipline is still a draft', () {
    final errors = AcademyCurriculum.validateNodes([
      n('f1', 'field', status: 'published'),
      n('d1', 'discipline', parentId: 'f1'),
      n('t1', 'track', parentId: 'd1', status: 'published'),
    ]);
    expect(errors, contains('لا ينشر العنصر قبل نشر المستوى الأعلى: t1'));
  });

  test('a track whose whole parent chain is published has no publication error',
      () {
    final errors = AcademyCurriculum.validateNodes([
      n('f1', 'field', status: 'published'),
      n('d1', 'discipline', parentId: 'f1', status: 'published'),
      n('t1', 'track', parentId: 'd1', status: 'published'),
    ]);
    expect(errors.any((e) => e.contains('لا ينشر')), isFalse);
  });
}
