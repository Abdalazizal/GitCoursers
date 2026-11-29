import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';

/// Section 02 item 02 (الأقسام التعليمية): sub-section rules checked by hand.
void main() {
  test('a section with valid, uniquely identified sub-sections has no errors',
      () {
    final errors = SectionRepository.check([
      {
        'id': 's1',
        'title': 'قسم',
        'children': [
          {'id': 'c1', 'title': 'فرعي'},
          {'id': 'c2', 'title': 'فرعي ٢'},
        ]
      },
    ]);
    expect(errors, isEmpty);
  });

  test('a sub-section id used under two different sections is refused', () {
    final errors = SectionRepository.check([
      {
        'id': 's1',
        'title': 'أ',
        'children': [
          {'id': 'c1', 'title': 'x'}
        ]
      },
      {
        'id': 's2',
        'title': 'ب',
        'children': [
          {'id': 'c1', 'title': 'y'}
        ]
      },
    ]);
    expect(errors, contains('معرّف قسم فرعي غير صالح أو مكرر'));
  });

  test(
      'a sub-section with a blank title is refused, and a non-list children field is refused',
      () {
    expect(
        SectionRepository.check([
          {
            'id': 's1',
            'title': 'أ',
            'children': [
              {'id': 'c1', 'title': '   '}
            ]
          },
        ]),
        contains('عنوان قسم فرعي مطلوب'));
    expect(
        SectionRepository.check([
          {'id': 's1', 'title': 'أ', 'children': 'none'},
        ]),
        contains('قائمة الأقسام التعليمية غير صالحة'));
  });

  test('a main section with a blank title is refused', () {
    expect(
        SectionRepository.check([
          {'id': 's1', 'title': '', 'children': <Map<String, dynamic>>[]},
        ]),
        contains('عنوان قسم رئيسي مطلوب'));
  });
}
