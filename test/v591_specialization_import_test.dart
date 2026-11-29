import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_specialization_import_service.dart';

void main() {
  final field =
      AcademyCurriculum.create(id: 'f1', type: 'field', title: 'علوم');
  String payload(List<Map<String, dynamic>> rows) => jsonEncode({
        'format': 'shca-specializations-v1',
        'specializations': rows,
      });
  test('accepts a valid specialization as a draft', () {
    final plan = AcademySpecializationImportService.prepare(
        payload([
          {
            'id': 'd1',
            'title': 'فيزياء',
            'parentId': 'f1',
            'specializationCode': 'PHY'
          },
        ]),
        [field],
        []);
    expect(plan['ready'], true);
    expect((plan['accepted'] as List).single['status'], 'draft');
  });
  test('rejects orphan specialization', () {
    final plan = AcademySpecializationImportService.prepare(
        payload([
          {'id': 'd1', 'title': 'فيزياء', 'parentId': 'missing'},
        ]),
        [field],
        []);
    expect(plan['ready'], false);
  });
  test('duplicate ids reject entire batch', () {
    final plan = AcademySpecializationImportService.prepare(
        payload([
          {'id': 'd1', 'title': 'فيزياء', 'parentId': 'f1'},
          {'id': 'd1', 'title': 'كيمياء', 'parentId': 'f1'},
        ]),
        [field],
        []);
    expect(plan['ready'], false);
  });
  test('JSON export excludes publication flags', () {
    final discipline = AcademyCurriculum.create(
        id: 'd1', type: 'discipline', title: 'فيزياء', parentId: 'f1');
    discipline['status'] = 'published';
    final result =
        AcademySpecializationImportService.exportJson([field, discipline]);
    expect(result.contains('published'), false);
    expect(result.contains('فيزياء'), true);
  });
}
