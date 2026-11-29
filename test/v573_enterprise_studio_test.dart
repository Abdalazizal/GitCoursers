import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/studio_component_layout.dart';
import 'package:smart_horizons_academy/core/home/studio_design_transfer.dart';
import 'package:smart_horizons_academy/core/home/studio_bulk_policy.dart';
import 'package:smart_horizons_academy/core/home/studio_requirement_audit.dart';
import 'package:smart_horizons_academy/features/home/widgets/studio_component_layout_view.dart';

Map<String, dynamic> card(int n,
        {bool locked = false, String group = 'study'}) =>
    {
      'id': 'dc_$n',
      'title': 'بطاقة $n',
      'body': 'بيانات محلية',
      'kind': 'note',
      'locked': locked,
      'group': group,
      'components': [
        {'type': 'heading', 'content': 'التقدم', 'gridSpan': 2},
        {'type': 'metric', 'content': '73', 'gridSpan': 1},
        {'type': 'text', 'content': 'شرح', 'gridSpan': 3, 'visible': false},
      ],
      'componentLayout': 'threeColumns',
    };

void main() {
  test('component layout normalizes invalid fields without losing legacy cards',
      () {
    final result = HomeDynamicCards.normalize([
      card(1),
      {
        ...card(2),
        'componentLayout': 'unknown',
        'components': [
          {'type': 'text', 'content': 'قديم'},
          {'type': 'metric', 'content': '12', 'gridSpan': 99},
        ],
      }
    ]);
    expect(result.length, 2);
    expect(result[0]['componentLayout'], 'threeColumns');
    expect(result[1]['componentLayout'], 'vertical');
    final parts = result[1]['components'] as List;
    expect(parts[0]['gridSpan'], 1);
    expect(parts[0]['visible'], true);
    expect(parts[1]['gridSpan'], 1);
    expect((result[0]['components'] as List)[2]['visible'], false);
  });

  test('adaptive component packing respects hidden items and spans', () {
    final parts = HomeDynamicCards.components(card(1)['components']);
    final rows = StudioComponentLayout.rows(parts, 3);
    expect(rows.length, 1);
    expect(rows.single.map((c) => c.span).toList(), [2, 1]);
    expect(rows.single.map((c) => c.index).toList(), [0, 1]);
    expect(StudioComponentLayout.rows(parts, 1).length, 2);
    expect(StudioComponentLayout.rows(parts, 8).length, 1);
    expect(StudioComponentLayout.rows([], 3), isEmpty);
    expect(
        StudioComponentLayout.rows([
          {'visible': false}
        ], 2),
        isEmpty);
  });

  test('responsive boundaries never build narrow columns', () {
    expect(StudioComponentLayout.columns('threeColumns', 320), 1);
    expect(StudioComponentLayout.columns('threeColumns', 550), 2);
    expect(StudioComponentLayout.columns('threeColumns', 900), 3);
    expect(StudioComponentLayout.columns('twoColumns', 900), 2);
    expect(StudioComponentLayout.columns('vertical', 900), 1);
    expect(StudioComponentLayout.columns('threeColumns', double.infinity), 1);
  });

  testWidgets('component view renders visible items and collapses on phone',
      (tester) async {
    final parts = HomeDynamicCards.components(card(1)['components']);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 320,
                child: StudioComponentLayoutView(
                    components: parts,
                    mode: 'threeColumns',
                    builder: (part) => Text(part['content'] as String))))));
    expect(find.text('التقدم'), findsOneWidget);
    expect(find.text('73'), findsOneWidget);
    expect(find.text('شرح'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('V2 design package preserves layouts across normalization and JSON', () {
    final original = HomeHub.normalizeSettings({
      'dailyGoalSeconds': 5400,
      'dynamicCards': [card(1)],
    });
    final exported = StudioDesignTransfer.encode(original);
    expect(jsonDecode(exported)['version'], 2);
    final decoded = StudioDesignTransfer.decode(exported);
    final next = StudioDesignTransfer.apply(
        HomeHub.normalizeSettings({'dailyGoalSeconds': 3600}), decoded,
        mode: 'replace');
    final restored = (next['dynamicCards'] as List).single as Map;
    expect(restored['componentLayout'], 'threeColumns');
    expect((restored['components'] as List).last['visible'], false);
    expect((next['dailyGoalSeconds'] as int),
        3600); // study data never overwritten
    expect(
        StudioDesignTransfer.decode(
            StudioDesignTransfer.encode(next))['dynamicCards'],
        isA<List>());
  });

  test('V2 checksum detects corruption without pretending authenticity', () {
    final baseline = HomeHub.normalizeSettings({
      'dynamicCards': [card(1)]
    });
    final envelope = jsonDecode(StudioDesignTransfer.encode(baseline)) as Map;
    (envelope['settings'] as Map)['dynamicCards'] = [card(2)];
    expect(() => StudioDesignTransfer.decode(jsonEncode(envelope)),
        throwsFormatException);
  });

  test('V1 legacy format supported but restricted to design allowlist', () {
    final old = jsonEncode({
      'format': StudioDesignTransfer.format,
      'version': 1,
      'settings': {
        'dynamicCards': [card(1)]
      }
    });
    final decoded = StudioDesignTransfer.decode(old);
    expect((decoded['dynamicCards'] as List).length, 1);
    final poisoned = jsonEncode({
      'format': StudioDesignTransfer.format,
      'version': 1,
      'settings': {
        'academic_results': [
          {'grade': 0}
        ]
      }
    });
    expect(() => StudioDesignTransfer.decode(poisoned), throwsFormatException);
  });

  test(
      'append is atomic: independent IDs, protected legacy design, no study changes',
      () {
    final current = HomeHub.normalizeSettings({
      'dailyGoalSeconds': 4200,
      'dynamicCards': [card(1, locked: true)],
    });
    final source = HomeHub.normalizeSettings({
      'dynamicCards': [card(1), card(2)]
    });
    final copy =
        StudioDesignTransfer.decode(StudioDesignTransfer.encode(source));
    final appended = StudioDesignTransfer.apply(current, copy, mode: 'append');
    final cards = appended['dynamicCards'] as List;
    expect(cards.length, 3);
    expect(cards.first['id'], 'dc_1');
    expect(cards.first['locked'], true);
    expect(cards.map((c) => c['id']).toSet().length, 3);
    expect(appended['dailyGoalSeconds'], 4200);
    expect((current['dynamicCards'] as List).length, 1);
  });

  test('append does not reuse deleted card ID retained by canvas', () {
    final current = HomeHub.normalizeSettings({
      'dynamicCards': [card(1)],
      'studioCanvasLayouts': {
        'phone': {
          'enabled': true,
          'tiles': {
            'dc_2': {'x': 0, 'y': 10, 'w': 4, 'h': 2},
          }
        }
      },
    });
    final updated = StudioDesignTransfer.apply(
        current,
        {
          'dynamicCards': [card(1)]
        },
        mode: 'append');
    final cards = updated['dynamicCards'] as List;
    expect(cards.last['id'], 'dc_3');
    expect(
        (((updated['studioCanvasLayouts'] as Map)['phone'] as Map)['tiles']
                as Map)
            .containsKey('dc_2'),
        true);
  });

  test('append rejects overflow without editing caller state', () {
    final current = HomeHub.normalizeSettings({
      'dynamicCards': [for (var i = 1; i <= 128; i++) card(i)],
    });
    final extra = {
      'dynamicCards': [card(1)]
    };
    expect(() => StudioDesignTransfer.apply(current, extra, mode: 'append'),
        throwsFormatException);
    expect((current['dynamicCards'] as List).length, 128);
  });

  test(
      'corrupted imports fail closed: duplicate IDs, unknown components, invalid dates',
      () {
    String legacy(Object cards) => jsonEncode({
          'format': StudioDesignTransfer.format,
          'version': 1,
          'settings': {'dynamicCards': cards}
        });
    expect(() => StudioDesignTransfer.decode(legacy([card(1), card(1)])),
        throwsFormatException);
    expect(
        () => StudioDesignTransfer.decode(legacy([
              {
                ...card(1),
                'components': [
                  {'type': 'unsafe_script', 'content': 'x'}
                ]
              }
            ])),
        throwsFormatException);
    expect(
        () => StudioDesignTransfer.decode(legacy([
              {...card(1), 'firstDate': 'not-a-date'}
            ])),
        throwsFormatException);
  });

  test('bulk policy preview protects locks, sections and user content', () {
    final original = HomeDynamicCards.normalize([
      card(1, locked: true),
      card(2),
      card(3, group: 'other'),
    ]);
    final plan =
        StudioBulkPolicy.prepare(original, 'studyFocus', group: 'study');
    expect(plan.eligible, 1);
    expect(plan.lockedSkipped, 1);
    expect(plan.changed, 1);
    expect(plan.after.first, original.first);
    expect(plan.after.last, original.last);
    expect(plan.after[1]['componentLayout'], 'vertical');
    expect(plan.after[1]['title'], original[1]['title']);
    expect((original[1]['componentLayout']), 'threeColumns');
  });

  test('bulk policies are idempotent and handle unknown commands', () {
    for (final operation in StudioBulkPolicy.operations.keys) {
      final first = StudioBulkPolicy.prepare([card(1), card(2)], operation);
      final second = StudioBulkPolicy.prepare(first.after, operation);
      expect(first.after.length, 2);
      expect(second.changed, 0, reason: operation);
    }
    expect(() => StudioBulkPolicy.prepare([], 'deleteEverything'),
        throwsFormatException);
  });

  test('requirements index remains unapproved with auditable scope', () {
    final snapshot = StudioRequirementAudit.snapshot(cards: 1, groups: 1);
    expect(snapshot['workingVersion'], matches(RegExp(r'^V5\.\d+$')));
    expect((snapshot['requirements'] as List).length,
        StudioRequirementAudit.requirements.length);
    expect(snapshot['flutterAnalyzePassed'], false);
    expect(snapshot['productionApproved'], false);
    expect(
        (snapshot['requirements'] as List)
            .every((row) => row['approved'] == false),
        true);
  });
}
