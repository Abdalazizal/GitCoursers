import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  test('catalog validates duplicate built-in or custom child IDs', () {
    final catalog = <Map<String, dynamic>>[
      {
        'id': 'section_01',
        'title': 'الرئيسية',
        'children': [
          {'id': 'a', 'title': 'لوحة الطالب'},
          {'id': 'a', 'title': 'مكرر'},
        ]
      },
    ];
    expect(SectionRepository.check(catalog), isNotEmpty);
    expect(
        SectionRepository.check([
          {
            'id': 'section_01',
            'title': 'الرئيسية',
            'children': [
              {'id': 'a', 'title': 'لوحة الطالب'},
            ]
          },
        ]),
        isEmpty);
  });

  test('backup round trip includes dashboard preferences, plan and catalog',
      () {
    final collections = <String, List<Map<String, dynamic>>>{
      HomeHub.settingsKey: [
        {
          'id': 'home_preferences',
          'title': 'إعدادات واجهة الرئيسية',
          ...HomeHub.normalizeSettings({
            'shortcuts': ['planner', 'books'],
            'dailyGoalMinutes': 90
          })
        },
      ],
      StudyPlan.key: [
        {
          'id': 'task-1',
          'nodeId': 'manual:task-1',
          'title': 'مهمة',
          'date': '2026-11-13',
          'minutes': 30,
          'done': false
        },
      ],
      SectionRepository.key: [
        {
          'id': 'section_01',
          'title': 'الرئيسية',
          'children': [
            {'id': 'section_01_item_01', 'title': 'لوحة الطالب'},
          ]
        },
      ],
    };
    final json = WorkspaceBackupCodec.encode(collections,
        exportedAt: DateTime(2026, 11, 13));
    final restored = WorkspaceBackupCodec.decode(json, collections.keys);
    expect(restored[HomeHub.settingsKey]!.first['dailyGoalMinutes'], 90);
    expect(restored[StudyPlan.key], hasLength(1));
    expect(StudyPlan.validate(restored[StudyPlan.key]!), isEmpty);
    expect(SectionRepository.check(restored[SectionRepository.key]!), isEmpty);
  });
}
