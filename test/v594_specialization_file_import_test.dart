import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_specialization_import_formats.dart';
import 'package:smart_horizons_academy/core/academy/academy_specialization_import_service.dart';

void main() {
  test(
      'CSV normalizes into the existing strict preview with draft-only records',
      () {
    final csv =
        'id,title,parentId,specializationCode,specializationOutcomes\r\n'
        'physics,فيزياء,science,PHY,تجارب|تحليل\r\n';
    final normalized = AcademySpecializationImportFormats.normalize(
        'sample.CSV', Uint8List.fromList(utf8.encode(csv)));
    final plan = AcademySpecializationImportService.prepare(normalized, [
      AcademyCurriculum.create(id: 'science', type: 'field', title: 'العلوم'),
    ], const []);
    expect(plan['ready'], isTrue);
    expect((plan['accepted'] as List).single['status'], 'draft');
    expect((plan['accepted'] as List).single['specializationOutcomes'],
        ['تجارب', 'تحليل']);
  });

  test('unknown columns and non-enveloped JSON fail closed', () {
    expect(
        () => AcademySpecializationImportFormats.normalize(
            'a.csv',
            Uint8List.fromList(
                utf8.encode('id,title,parentId,status\na,b,c,published'))),
        throwsFormatException);
    expect(
        () => AcademySpecializationImportFormats.normalize('a.json',
            Uint8List.fromList(utf8.encode('{"specializations":[]}'))),
        throwsFormatException);
  });

  test('CSV exports neutralize spreadsheet formula injection', () {
    final field =
        AcademyCurriculum.create(id: 'field', type: 'field', title: 'مجال');
    final specialization = AcademyCurriculum.create(
        id: 'd', type: 'discipline', title: '=cmd', parentId: 'field');
    expect(
        AcademySpecializationImportService.exportCsv([field, specialization]),
        contains("\"'=cmd\""));
  });
}
