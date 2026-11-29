import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_workspace_collections.dart';
import 'package:smart_horizons_academy/core/enterprise/requirement_tracker.dart';
import 'package:smart_horizons_academy/core/learning/review_policy.dart';

void main() {
  test('dynamic workspaces follow stable parent and child IDs', () {
    final sections = <Map<String, dynamic>>[
      {
        'id': 'section_01',
        'title': 'الرئيسية',
        'children': [
          {'id': 'section_01_item_01', 'title': 'لوحة الطالب'},
          {'id': 'custom_42', 'title': 'قسم مخصص'},
        ]
      },
      {
        'id': 'section_02',
        'title': 'الأكاديمية',
        'children': [
          {'id': 'other', 'title': 'مكتبة خاصة'},
        ]
      },
    ];
    expect(CatalogWorkspaceCollections.keysFor(sections), [
      'section_content_section_01_section_01_item_01',
      'section_content_section_01_custom_42',
      'section_content_section_02_other',
      RequirementTracker.key,
      ReviewPolicy.key,
    ]);
  });
  test('over-limit catalog fails instead of silently omitting collections', () {
    final sections = <Map<String, dynamic>>[
      {
        'id': 'section_01',
        'children': [
          for (var i = 0; i < 2001; i++) {'id': 'child_$i'}
        ]
      }
    ];
    expect(() => CatalogWorkspaceCollections.keysFor(sections),
        throwsFormatException);
  });
}
