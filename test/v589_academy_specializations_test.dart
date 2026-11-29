import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_specializations.dart';

void main() {
  test('duplicate titles are scoped to their field', () {
    final rows = AcademySpecializations.audit([
      {'id': 'f1', 'type': 'field', 'archived': false},
      {'id': 'f2', 'type': 'field', 'archived': false},
      {
        'id': 'd1',
        'type': 'discipline',
        'parentId': 'f1',
        'title': 'علوم  الحاسب',
        'archived': false,
        'status': 'draft'
      },
      {
        'id': 'd2',
        'type': 'discipline',
        'parentId': 'f1',
        'title': 'علوم الحاسب',
        'archived': false,
        'status': 'draft'
      },
      {
        'id': 'd3',
        'type': 'discipline',
        'parentId': 'f2',
        'title': 'علوم الحاسب',
        'archived': false,
        'status': 'draft'
      },
    ]);
    expect(
        (rows[0]['issues'] as List).contains('duplicate_title_in_field'), true);
    expect(
        (rows[1]['issues'] as List).contains('duplicate_title_in_field'), true);
    expect((rows[2]['issues'] as List).contains('duplicate_title_in_field'),
        false);
  });
  test('metadata rejects invalid code and capacity', () {
    final errors = AcademySpecializations.validateMetadata({
      'type': 'discipline',
      'id': 'x',
      'specializationCode': '!',
      'studentCapacity': -1
    });
    expect(errors.length, 2);
  });
  test('published specialization requires academic owner', () {
    final report = AcademySpecializations.audit([
      {'id': 'f', 'type': 'field', 'archived': false},
      {
        'id': 'd',
        'type': 'discipline',
        'parentId': 'f',
        'title': 'برمجة',
        'archived': false,
        'status': 'published'
      }
    ]);
    expect(
        (report.single['issues'] as List)
            .contains('published_without_academic_owner'),
        true);
  });
  test('archived specialization reports active tracks', () {
    final report = AcademySpecializations.audit([
      {'id': 'f', 'type': 'field', 'archived': false},
      {
        'id': 'd',
        'type': 'discipline',
        'parentId': 'f',
        'title': 'برمجة',
        'archived': true,
        'status': 'draft'
      },
      {'id': 't', 'type': 'track', 'parentId': 'd', 'archived': false}
    ]);
    expect(
        (report.single['issues'] as List)
            .contains('archived_with_active_tracks'),
        true);
  });
}
