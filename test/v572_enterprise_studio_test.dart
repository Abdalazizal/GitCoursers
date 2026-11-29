import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/studio_design_versions.dart';
import 'package:smart_horizons_academy/core/home/studio_template_collections.dart';
import 'package:smart_horizons_academy/core/home/studio_component_transfer.dart';
import 'package:smart_horizons_academy/core/home/studio_canvas_organizer.dart';
import 'package:smart_horizons_academy/core/home/studio_free_canvas.dart';
import 'package:smart_horizons_academy/core/home/studio_requirement_audit.dart';

void main() {
  Map<String, dynamic> make(int n, {bool locked = false, String group = ''}) =>
      {
        'id': 'dc_$n',
        'title': 'بطاقة $n',
        'body': 'محتوى $n',
        'kind': 'note',
        'locked': locked,
        'group': group,
        'components': [
          {'type': 'text', 'content': 'بيانات $n'}
        ],
      };

  test('5 persistent design versions survive JSON and home normalization', () {
    final original = HomeHub.normalizeSettings({
      'dynamicCards': [make(1), make(2)]
    });
    var versions = <Map<String, dynamic>>[];
    for (var n = 0; n < StudioDesignVersions.maxVersions; n++) {
      versions = StudioDesignVersions.capture(
          versions, original, 'نسخة $n', DateTime.utc(2026, 11, 19, 12, 0, n));
    }
    expect(versions.length, 5);
    final upgraded = HomeHub.normalizeSettings(jsonDecode(jsonEncode({
      ...original,
      'studioVersions': versions,
    })) as Map<String, dynamic>);
    expect((upgraded['studioVersions'] as List).length, 5);
    expect(
        () => StudioDesignVersions.capture(
            versions, original, 'السادسة', DateTime.now()),
        throwsFormatException);
  });

  test('saved snapshots are deep copies and rollback preserves student prefs',
      () {
    final initial = HomeHub.normalizeSettings({
      'dailyGoalMinutes': 40,
      'dynamicCards': [make(1)],
    });
    final versions = StudioDesignVersions.capture(
        null, initial, 'قبل التعديل', DateTime.utc(2026, 11, 19));
    final next = HomeHub.normalizeSettings({
      ...initial,
      'dailyGoalMinutes': 90,
      'dailyGoalSeconds': 5400,
      'dynamicCards': [make(2)],
      'studioVersions': versions
    });
    final restored =
        StudioDesignVersions.restore(versions, versions.first['id'], next);
    final normalized = HomeHub.normalizeSettings(restored);
    expect((normalized['dynamicCards'] as List).single['id'], 'dc_1');
    expect(normalized['dailyGoalMinutes'], 90); // learning data unchanged
    expect((normalized['studioVersions'] as List).length, 1);
    final diff =
        StudioDesignVersions.comparison(versions, versions.first['id'], next);
    expect(diff['savedCards'], 1);
    expect(diff['changedSections'], greaterThan(0));
    expect(jsonEncode(diff).contains('محتوى'), false);
  });

  test('snapshot rejects invalid labels, unknown fields, and oversize content',
      () {
    final initial = HomeHub.normalizeSettings({
      'dynamicCards': [make(1)]
    });
    expect(() => StudioDesignVersions.capture([], initial, '', DateTime.now()),
        throwsFormatException);
    expect(
        () =>
            StudioDesignVersions.capture([], initial, 'x' * 49, DateTime.now()),
        throwsFormatException);
    final good =
        StudioDesignVersions.capture([], initial, 'آمنة', DateTime.now());
    final bad = {
      ...good.single,
      'design': {
        'grade_records': [1, 2, 3]
      }
    };
    expect(StudioDesignVersions.normalize([bad]), isEmpty);
    expect(StudioDesignVersions.normalize([good.first]).length, 1);
    expect(StudioDesignVersions.remove(good, good.first['id']), isEmpty);
    expect(() => StudioDesignVersions.restore(good, 'sv_0', initial),
        throwsFormatException);
  });

  test('six full studio collections insert 3-4 cards each safely', () {
    for (final suite in StudioTemplateCollections.collections.entries) {
      final result =
          StudioTemplateCollections.install([make(1, locked: true)], suite.key);
      expect(result.length, StudioTemplateCollections.count(suite.key) + 1);
      expect(result.first['locked'], true);
      expect(result.map((e) => e['id']).toSet().length, result.length);
      expect(result.skip(1).every((e) => e['group'] != ''), true);
      expect(result.skip(1).every((e) => (e['components'] as List).isNotEmpty),
          true);
    }
  });

  test('atomic suite install refuses overflow rather than partially inserting',
      () {
    final full = [for (var n = 1; n <= 126; n++) make(n)];
    expect(() => StudioTemplateCollections.install(full, 'study_day'),
        throwsFormatException);
    expect(full.length, 126);
    expect(() => StudioTemplateCollections.install([], 'not_found'),
        throwsFormatException);
  });

  test('repeated suite insertion creates unique card IDs and groups', () {
    final first = StudioTemplateCollections.install([], 'study_day');
    final second = StudioTemplateCollections.install(first, 'study_day');
    expect(second.length, 8);
    expect(HomeDynamicCards.groups(second).length, 2);
    expect(second.map((e) => e['id']).toSet().length, 8);
  });

  test('copy/paste preserves style and rejects locked target and overflow', () {
    final cards =
        HomeDynamicCards.normalize([make(1), make(2), make(3, locked: true)]);
    final parts = StudioComponentTransfer.copy(cards.first);
    final updated = StudioComponentTransfer.append(cards, 'dc_2', parts);
    expect((updated[1]['components'] as List).length, 2);
    expect((cards[1]['components'] as List).length, 1);
    expect(() => StudioComponentTransfer.append(cards, 'dc_3', parts),
        throwsFormatException);
    expect(() => StudioComponentTransfer.append(cards, 'bad', parts),
        throwsFormatException);
    expect(() => StudioComponentTransfer.append(cards, 'dc_2', []),
        throwsFormatException);
    final tooMany = [
      for (var n = 0; n < 24; n++) {'type': 'text', 'content': '$n'}
    ];
    expect(() => StudioComponentTransfer.append(cards, 'dc_2', tooMany),
        throwsFormatException);
    expect(
        () => StudioComponentTransfer.append(cards, 'dc_2', [
              {'type': 'html', 'content': '<script>alert(1)</script>'},
            ]),
        throwsFormatException);
  });

  test(
      'component transfer rejects a second image but permits text plus one image',
      () {
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1Pe'
        'AAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC';
    final cards = HomeDynamicCards.normalize([
      {
        ...make(1),
        'components': [
          {'type': 'image', 'content': 'رسم تعليمي', 'data': png},
        ]
      },
      make(2),
      {
        ...make(3),
        'components': [
          {'type': 'image', 'content': 'رسم آخر', 'data': png},
        ]
      },
    ]);
    final parts = StudioComponentTransfer.copy(cards.first);
    final result = StudioComponentTransfer.append(cards, 'dc_2', parts);
    expect((result[1]['components'] as List).length, 2);
    expect(() => StudioComponentTransfer.append(cards, 'dc_3', parts),
        throwsFormatException);
  });

  test('compact preserves locked coordinates and is viewport-isolated', () {
    final cards = HomeDynamicCards.normalize([
      make(1),
      make(2, locked: true),
      make(3),
    ]);
    final raw = {
      'phone': {
        'enabled': true,
        'tiles': {
          'dc_2': {'x': 0, 'y': 12, 'w': 4, 'h': 2},
          'dc_1': {'x': 0, 'y': 20, 'w': 4, 'h': 2},
          'dc_3': {'x': 0, 'y': 30, 'w': 4, 'h': 2},
        }
      },
      'tablet': {
        'enabled': true,
        'tiles': {
          'dc_1': {'x': 0, 'y': 45, 'w': 8, 'h': 2},
        }
      }
    };
    final before = StudioFreeCanvas.normalize(raw);
    final result = StudioCanvasOrganizer.compact(raw, cards, 'phone');
    final positions = StudioFreeCanvas.resolved(cards, result, 'phone');
    expect(positions['dc_2']!['y'], 12);
    expect(positions['dc_1']!['y'], 0);
    expect(positions['dc_3']!['y'], 2);
    expect(result['tablet'], before['tablet']);
    expect(() => StudioCanvasOrganizer.compact(raw, cards, 'console'),
        throwsFormatException);
  });

  test('locked stored anchor takes priority over an overlapping editable card',
      () {
    final cards = HomeDynamicCards.normalize([make(1), make(2, locked: true)]);
    final raw = {
      'phone': {
        'enabled': true,
        'tiles': {
          'dc_1': {'x': 0, 'y': 0, 'w': 4, 'h': 2},
          'dc_2': {'x': 0, 'y': 0, 'w': 4, 'h': 2},
        }
      }
    };
    final compact = StudioCanvasOrganizer.compact(raw, cards, 'phone');
    final placements = (compact['phone'] as Map)['tiles'] as Map;
    expect((placements['dc_2'] as Map)['y'], 0);
    expect((placements['dc_1'] as Map)['y'], 2);
  });

  test('requirements catalog is explicit and never approves untested code', () {
    final ids = StudioRequirementAudit.requirements.map((r) => r.id).toSet();
    // The catalog grows with each release; ids stay unique and only grow.
    expect(ids.length, StudioRequirementAudit.requirements.length);
    expect(ids.length, greaterThanOrEqualTo(30));
    final evidence = StudioRequirementAudit.snapshot(cards: 0, groups: 0);
    expect(evidence['workingVersion'], matches(RegExp(r'^V5\.\d+$')));
    expect(evidence['productionApproved'], false);
    expect(
        StudioRequirementAudit.requirements
            .every((r) => r.toJson()['approved'] == false),
        true);
  });
}
