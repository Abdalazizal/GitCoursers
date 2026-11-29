import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/studio_free_canvas.dart';
import 'package:smart_horizons_academy/core/home/studio_card_media.dart';
import 'package:smart_horizons_academy/core/home/studio_appearance_engine.dart';
import 'package:smart_horizons_academy/core/home/studio_design_diagnostics.dart';
import 'package:smart_horizons_academy/core/home/studio_requirement_audit.dart';

void main() {
  Map<String, dynamic> card(int n, {bool locked = false, String group = ''}) =>
      {
        'id': 'dc_$n',
        'title': 'بطاقة $n',
        'body': 'النص',
        'kind': 'note',
        'locked': locked,
        'group': group,
      };

  test('new free canvas defaults to disabled for every device', () {
    final prefs = HomeHub.normalizeSettings(null);
    final canvas = prefs['studioCanvasLayouts'];
    for (final device in StudioFreeCanvas.devices.keys) {
      expect(StudioFreeCanvas.enabled(canvas, device), false);
      expect(
          StudioFreeCanvas.resolved([card(1), card(2)], canvas, device).length,
          2);
    }
  });

  test('moves, bounds, locks, and collisions never modify another viewport',
      () {
    final cards = [card(1), card(2), card(3, locked: true)];
    final original = StudioFreeCanvas.toggle(null, 'desktop', true);
    final initial = StudioFreeCanvas.resolved(cards, original, 'desktop');
    final first = initial['dc_1']!;
    final moved =
        StudioFreeCanvas.change(original, cards, 'desktop', 'dc_1', dy: 6);
    expect(StudioFreeCanvas.enabled(moved, 'desktop'), true);
    expect(StudioFreeCanvas.enabled(moved, 'phone'), false);
    expect(StudioFreeCanvas.resolved(cards, moved, 'desktop')['dc_1']!['y'],
        first['y']! + 6);
    expect(
        StudioFreeCanvas.change(moved, cards, 'desktop', 'dc_3', dy: 1), moved);
    expect(StudioFreeCanvas.change(moved, cards, 'desktop', 'dc_1', dx: -99),
        moved);
    // Attempt to occupy the locked card's coordinate exactly.
    final slot = StudioFreeCanvas.resolved(cards, moved, 'desktop')['dc_3']!;
    final now = StudioFreeCanvas.resolved(cards, moved, 'desktop')['dc_1']!;
    final conflict = StudioFreeCanvas.change(moved, cards, 'desktop', 'dc_1',
        dx: slot['x']! - now['x']!, dy: slot['y']! - now['y']!);
    expect(conflict, moved);
  });

  test('invalid or overlapping stored positions are repaired, not executed',
      () {
    final stored = {
      'phone': {
        'enabled': true,
        'tiles': {
          'dc_1': {'x': 0, 'y': 0, 'w': 4, 'h': 2},
          'dc_2': {'x': 0, 'y': 0, 'w': 4, 'h': 2},
          'dc_3': {'x': -10, 'y': 0, 'w': 4, 'h': 2},
          'bad': {'x': 0, 'y': 0, 'w': 4, 'h': 2},
        }
      }
    };
    final positions =
        StudioFreeCanvas.resolved([card(1), card(2), card(3)], stored, 'phone');
    final spans = positions.values.map((p) => '${p['y']}').toSet();
    expect(spans.length, 3);
    expect(
        StudioFreeCanvas.normalize(stored)['phone']['tiles'].containsKey('bad'),
        false);
  });

  test('per-device layout is persisted through normal home preferences', () {
    final initial = HomeHub.normalizeSettings({
      'dynamicCards': [card(1), card(2)]
    });
    final canvas =
        StudioFreeCanvas.toggle(initial['studioCanvasLayouts'], 'tablet', true);
    final updated = StudioFreeCanvas.change(
        canvas, initial['dynamicCards'], 'tablet', 'dc_1',
        dy: 6);
    final roundTrip = HomeHub.normalizeSettings(jsonDecode(jsonEncode({
      ...initial,
      'studioCanvasLayouts': updated,
    })) as Map<String, dynamic>);
    expect(roundTrip['studioCanvasLayouts'], updated);
    expect(StudioFreeCanvas.enabled(roundTrip['studioCanvasLayouts'], 'tablet'),
        true);
    expect(StudioFreeCanvas.enabled(roundTrip['studioCanvasLayouts'], 'phone'),
        false);
  });

  test('embedded picture validates file magic, size, max images, and budget',
      () {
    // Complete one-pixel PNG with IDAT/IEND, rather than a forged IHDR.
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1Pe'
        'AAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC');
    final text = StudioCardMedia.encode(png)!;
    expect(StudioCardMedia.mime(StudioCardMedia.decode(text)!), 'image/png');
    final oversizedDimensions = Uint8List.fromList([...png]);
    oversizedDimensions[18] = 0x10;
    oversizedDimensions[19] = 0x00;
    expect(StudioCardMedia.encode(oversizedDimensions), null);
    expect(
        StudioCardMedia.encode(Uint8List.fromList(png.sublist(0, 30))), null);
    expect(
        StudioCardMedia.encode(
            Uint8List.fromList(png.sublist(0, png.length - 12))),
        null);
    expect(
        StudioCardMedia.decode(base64Encode(Uint8List.fromList([0, 1, 2, 3]))),
        null);
    expect(
        StudioCardMedia.encode(Uint8List(StudioCardMedia.maxBytes + 1)), null);
    final cardWithPicture = {
      ...card(1),
      'components': [
        {'type': 'image', 'content': 'وصف الصورة', 'data': text},
        {'type': 'image', 'content': 'مكرر', 'data': text},
      ],
    };
    expect(StudioCardMedia.withinBudget([cardWithPicture]), false);
    final parts = HomeDynamicCards.normalize([cardWithPicture])
        .single['components'] as List;
    expect(parts.length, 1);
    expect(parts.single['data'], text);
    expect(
        StudioCardMedia.withinBudget([
          {
            ...cardWithPicture,
            'components': [parts.single],
          }
        ]),
        true);
  });

  test('new local metrics are bounded and do not fetch external data', () {
    String metric(String source,
            {int tasks = 8, int done = 3, double score = 85}) =>
        HomeDynamicCards.liveMetric({'source': source},
            tasksCount: tasks,
            resultsCount: 4,
            completedTasks: done,
            averageScore: score);
    expect(metric('completed_tasks'), '3');
    expect(metric('remaining_tasks'), '5');
    expect(metric('completion_rate'), '38%');
    expect(metric('average_score'), '85%');
    expect(metric('completion_rate', tasks: 0, done: 0), '0%');
    expect(metric('average_score', score: 180), '100%');
  });

  test('appearance palettes are deterministic and respect locked cards', () {
    expect(StudioAppearanceEngine.palettes.length, greaterThanOrEqualTo(5));
    expect(StudioAppearanceEngine.contrast('#FFFFFF', '#000000'),
        closeTo(21, 0.01));
    expect(StudioAppearanceEngine.bestForeground('#FFFFFF'), '#000000');
    expect(StudioAppearanceEngine.bestForeground('#000000'), '#FFFFFF');
    final cards = [
      card(1, group: 'مؤشرات'),
      card(2, group: 'مؤشرات', locked: true),
      card(3, group: 'دراسة')
    ];
    final result = StudioAppearanceEngine.applyGroup(cards, 'مؤشرات', 'royal');
    expect(result[0]['backgroundColor'], '#211A44');
    expect(result[1]['backgroundColor'], '#202C46');
    expect(result[2]['backgroundColor'], '#202C46');
  });

  test('design audit flags contrast, image alternatives and invalid media', () {
    final normal = card(1);
    final risks = [
      {
        ...normal,
        'foregroundColor': '#FFFFFF',
        'backgroundColor': '#FFFFFF',
        'autoContrast': false,
        'components': [
          {'type': 'image', 'content': '', 'data': null},
          {
            'type': 'text',
            'content': 'نص فاتح',
            'surfaceEnabled': true,
            'surfaceColor': '#FFFFFF'
          },
        ]
      },
    ];
    final findings = StudioDesignDiagnostics.inspect(risks, null);
    expect(findings.any((f) => f.code == 'CARD_CONTRAST'), true);
    expect(findings.any((f) => f.code == 'COMPONENT_CONTRAST'), true);
    expect(findings.any((f) => f.code == 'MEDIA_BUDGET'), true);
    final report = StudioDesignDiagnostics.summary(risks, null);
    expect(report['productionApproved'], false);
    expect(jsonEncode(report).contains('نص فاتح'), false);
  });

  test('opt-in contrast repair leaves locked cards unchanged', () {
    final risky = [
      {
        ...card(1),
        'autoContrast': false,
        'backgroundColor': '#FFFFFF',
        'foregroundColor': '#FFFFFF'
      },
      {
        ...card(2, locked: true),
        'autoContrast': false,
        'backgroundColor': '#FFFFFF',
        'foregroundColor': '#FFFFFF'
      },
    ];
    final repaired = StudioDesignDiagnostics.repairContrast(risky);
    expect(repaired.first['autoContrast'], true);
    expect(repaired.first['foregroundColor'], '#000000');
    expect(repaired.last['foregroundColor'], '#FFFFFF');
    expect(repaired.last['autoContrast'], false);
  });

  test('requirements remain unapproved until runtime evidence exists', () {
    final snapshot = StudioRequirementAudit.snapshot(cards: 2, groups: 1);
    expect(snapshot['productionApproved'], false);
    expect(snapshot['workingVersion'], matches(RegExp(r'^V5\.\d+$')));
    expect((snapshot['requirements'] as List).length, greaterThanOrEqualTo(21));
    expect(
        (snapshot['requirements'] as List)
            .every((r) => (r as Map)['approved'] == false),
        true);
  });
}
