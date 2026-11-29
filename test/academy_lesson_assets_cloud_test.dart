import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_lesson_assets_cloud.dart';

void main() {
  final id = 'a_0123456789ABCDEFGHIJKL';
  final valid = <String, dynamic>{
    'recordId': id,
    'institutionId': 'school_01',
    'lessonId': 'lesson_1',
    'filename': 'ملف.pdf',
    'mimeType': 'application/pdf',
    'sizeBytes': 120,
    'sha256': 'a' * 64,
    'status': 'published',
    'revision': 3,
  };
  test('generated ids have strict URL-safe length', () {
    for (var i = 0; i < 5; i++) {
      final asset = AcademyLessonAssetsCloud.newId();
      expect(asset.length, 24);
      expect(
          AcademyLessonAssetsCloud.storagePath('school_01', 'lesson_1', asset),
          'academy_lesson_assets/school_01/lesson_1/$asset');
    }
  });
  test('only strictly matched PDF bytes and filename pass', () {
    final bytes = Uint8List.fromList([
      ...'%PDF-1.7\n'.codeUnits,
      ...List<int>.filled(30, 0),
      ...'%%EOF'.codeUnits,
    ]);
    expect(
        AcademyLessonAssetsCloud.mimeFor('كتاب.pdf', bytes), 'application/pdf');
    expect(AcademyLessonAssetsCloud.mimeFor('كتاب.png', bytes), isNull);
    expect(AcademyLessonAssetsCloud.mimeFor('../كتاب.pdf', bytes), isNull);
    expect(AcademyLessonAssetsCloud.mimeFor(' كتاب.pdf', bytes), isNull);
  });
  test('student sees only matching published asset metadata', () {
    Map<String, dynamic>? view(Map<String, dynamic> row,
            {bool staff = false}) =>
        AcademyLessonAssetsCloud.readable(id, row,
            institutionId: 'school_01', lessonId: 'lesson_1', staff: staff);
    expect(view(valid), isNotNull);
    expect(view({...valid, 'status': 'submitted'}), isNull);
    expect(view({...valid, 'status': 'submitted'}, staff: true), isNotNull);
    expect(view({...valid, 'institutionId': 'other'}), isNull);
    expect(view({...valid, 'sha256': 'invalid'}), isNull);
  });
}
