import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout_service.dart';
import 'package:smart_horizons_academy/core/home/studio_requirement_audit.dart';
import 'package:smart_horizons_academy/core/home/studio_revision_log.dart';

class _StudioMemorySettings implements HomeSettingsPersistence {
  String? raw;
  @override
  String? readRaw() => raw;
  @override
  List<Map<String, dynamic>> readRecords() => raw == null
      ? []
      : (jsonDecode(raw!) as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
  @override
  Future<void> compareAndSet(List<Map<String, dynamic>> records,
      {required String? expectedRaw}) async {
    if (raw != expectedRaw) throw StateError('stale design update');
    raw = jsonEncode(records);
  }
}

void main() {
  Map<String, dynamic> card(int id,
          {String group = '',
          bool locked = false,
          String? title,
          bool visible = true}) =>
      {
        'id': 'dc_$id',
        'title': title ?? 'بطاقة $id',
        'body': 'نص',
        'kind': 'note',
        'group': group,
        'locked': locked,
        'visible': visible,
        'components': [
          {'type': 'heading', 'content': 'قسم $id'}
        ],
      };
  List<String> ids(Object? cards, String device) =>
      HomeDynamicCards.orderedCards(cards, device)
          .map((e) => e['id'] as String)
          .toList();

  test('device order is independent and legacy ordering is preserved', () {
    final original = [card(1), card(2), card(3), card(4)];
    expect(ids(original, 'phone'), ['dc_1', 'dc_2', 'dc_3', 'dc_4']);
    final phone = HomeDynamicCards.reorderForDevice(original, 'phone', 0, 3);
    expect(ids(phone, 'phone'), ['dc_2', 'dc_3', 'dc_4', 'dc_1']);
    expect(ids(phone, 'tablet'), ['dc_1', 'dc_2', 'dc_3', 'dc_4']);
    expect(ids(phone, 'desktop'), ['dc_1', 'dc_2', 'dc_3', 'dc_4']);
    final desktop = HomeDynamicCards.reorderForDevice(phone, 'desktop', 3, 1);
    expect(ids(desktop, 'phone'), ['dc_2', 'dc_3', 'dc_4', 'dc_1']);
    expect(ids(desktop, 'desktop'), ['dc_1', 'dc_4', 'dc_2', 'dc_3']);
    expect(ids(desktop, 'tablet'), ['dc_1', 'dc_2', 'dc_3', 'dc_4']);
  });

  test('locked card stays in original slot even as others pass across it', () {
    final original = [card(1), card(2, locked: true), card(3), card(4)];
    final moved = HomeDynamicCards.reorderForDevice(original, 'tablet', 0, 3);
    expect(ids(moved, 'tablet'), ['dc_3', 'dc_2', 'dc_4', 'dc_1']);
    expect(ids(moved, 'phone'), ['dc_1', 'dc_2', 'dc_3', 'dc_4']);
    expect(
        ids(HomeDynamicCards.reorderForDevice(moved, 'tablet', 1, 0), 'tablet'),
        ['dc_3', 'dc_2', 'dc_4', 'dc_1']);
    expect(
        ids(HomeDynamicCards.reorderForDevice(moved, 'tablet', 0, 1), 'tablet'),
        ['dc_3', 'dc_2', 'dc_4', 'dc_1']);
  });

  test('independent heights are bounded and survive normalization', () {
    final normalized = HomeDynamicCards.normalize([
      {
        ...card(1),
        'minHeight': 140,
        'phoneMinHeight': 180,
        'tabletMinHeight': 260,
        'desktopMinHeight': 700,
      }
    ]).single;
    expect(HomeDynamicCards.heightForDevice(normalized, 'phone'), 180);
    expect(HomeDynamicCards.heightForDevice(normalized, 'tablet'), 260);
    expect(HomeDynamicCards.heightForDevice(normalized, 'desktop'), 600);
    expect(HomeDynamicCards.heightForDevice(normalized, 'invalid'), 140);
    expect(
        HomeDynamicCards.heightForDevice(
            HomeDynamicCards.normalize([card(1)]).single, 'phone'),
        120);
  });

  test('invalid date windows cannot be saved silently', () {
    expect(HomeDynamicCards.validDateWindow('', ''), true);
    expect(HomeDynamicCards.validDateWindow('2026-11-19', '2026-12-19'), true);
    expect(HomeDynamicCards.validDateWindow('2026-12-19', '2026-11-19'), false);
    expect(HomeDynamicCards.validDateWindow('2026-02-30', ''), false);
    expect(HomeDynamicCards.validDateWindow('bad', ''), false);
  });

  test('invalid device and indices do not edit collection', () {
    final cards = [card(1), card(2)];
    expect(
        ids(HomeDynamicCards.reorderForDevice(cards, 'unknown', 0, 1), 'phone'),
        ['dc_1', 'dc_2']);
    expect(
        ids(HomeDynamicCards.reorderForDevice(cards, 'phone', -1, 1), 'phone'),
        ['dc_1', 'dc_2']);
    expect(
        ids(HomeDynamicCards.reorderForDevice(cards, 'phone', 0, 8), 'phone'),
        ['dc_1', 'dc_2']);
    expect(
        HomeDynamicCards.normalize([
          {
            ...card(1),
            'orderPhone': 900,
            'orderTablet': -2,
            'orderDesktop': 1,
          }
        ]).single['orderPhone'],
        -1);
  });

  test('group bulk operations preserve pinned and unrelated cards', () {
    final cards = [
      card(1, group: 'دراسة'),
      card(2, group: 'دراسة', locked: true),
      card(3, group: 'عمل')
    ];
    final fav = HomeDynamicCards.setGroupFavorite(cards, 'دراسة', true);
    expect(fav.map((c) => c['favorite']), [true, false, false]);
    final hidden = HomeDynamicCards.setGroupVisibility(fav, 'دراسة', false);
    expect(hidden.map((c) => c['visible']), [false, true, true]);
    final renamed =
        HomeDynamicCards.updateGroup(hidden, 'جديد', fromGroup: 'دراسة');
    expect(renamed.map((c) => c['group']), ['جديد', 'دراسة', 'عمل']);
    expect(HomeDynamicCards.groups(renamed), ['جديد', 'دراسة', 'عمل']);
  });

  test('duplicate safely trims long titles and retains components', () {
    final original = [card(1, title: 'ص' * 55)];
    final copy = HomeDynamicCards.duplicate(original, 'dc_1');
    expect(copy.length, 2);
    expect((copy.last['title'] as String).length, lessThanOrEqualTo(55));
    expect(copy.last['id'], 'dc_2');
    expect(copy.last['components'], copy.first['components']);
    expect(
        HomeDynamicCards.duplicate([card(1, locked: true)], 'dc_1').length, 1);
  });

  test('HomeHub normalization preserves ranks and studio settings', () {
    final cards =
        HomeDynamicCards.reorderForDevice([card(1), card(2)], 'phone', 0, 1);
    final settings = HomeHub.normalizeSettings({'dynamicCards': cards});
    expect(ids(settings['dynamicCards'], 'phone'), ['dc_2', 'dc_1']);
    expect(ids(HomeHub.normalizeSettings(settings)['dynamicCards'], 'phone'),
        ['dc_2', 'dc_1']);
  });

  test(
      'revision trail is bounded, sanitizes invalid history, and preserves metadata',
      () {
    var log = <Map<String, dynamic>>[];
    for (var i = 0; i < 55; i++) {
      log = StudioRevisionLog.append(log,
          timestamp: DateTime(2026, 11, 19, 10, 0, 0, i), category: 'cards');
    }
    expect(log.length, StudioRevisionLog.maxEntries);
    expect(log.first['category'], 'cards');
    expect(
        StudioRevisionLog.append(log,
                timestamp: DateTime(2026, 11, 20),
                category: 'layout',
                replay: true)
            .last['action'],
        'undo_redo');
    expect(
        StudioRevisionLog.normalize([
          {'id': 'oops', 'at': 'bad', 'action': 'edit', 'category': 'cards'}
        ]),
        isEmpty);
    expect(
        HomeHub.normalizeSettings({'studioRevisions': log})['studioRevisions'],
        log);
  });

  test('persisted device ranks and revision log retain CAS conflict safety',
      () async {
    final storage = _StudioMemorySettings();
    final service = HomeLayoutService.withStorage(storage);
    final ordered =
        HomeDynamicCards.reorderForDevice([card(1), card(2)], 'desktop', 0, 1);
    final revisions = StudioRevisionLog.append([],
        category: 'cards', timestamp: DateTime(2026, 11, 19));
    final saved = await service.save({
      ...service.read(),
      'dynamicCards': ordered,
      'studioRevisions': revisions
    }, expectedRaw: null);
    expect(ids(saved['dynamicCards'], 'desktop'), ['dc_2', 'dc_1']);
    expect(
        StudioRevisionLog.normalize(service.read()['studioRevisions']).length,
        1);
    final oldRaw = storage.raw;
    await service
        .save({...service.read(), 'layoutGap': 18.0}, expectedRaw: oldRaw);
    await expectLater(
        service
            .save({...service.read(), 'layoutGap': 19.0}, expectedRaw: oldRaw),
        throwsStateError);
    expect(ids(service.read()['dynamicCards'], 'desktop'), ['dc_2', 'dc_1']);
  });

  test('audit has stable unique IDs, evidence, and no false completion', () {
    final requirements = StudioRequirementAudit.requirements;
    expect(requirements.map((r) => r.id).toSet().length, requirements.length);
    expect(
        requirements.every((r) =>
            r.title.isNotEmpty &&
            r.evidence.isNotEmpty &&
            r.acceptance.isNotEmpty),
        isTrue);
    final counts = StudioRequirementAudit.counts();
    expect(counts.values.reduce((a, b) => a + b), requirements.length);
    final snapshot = StudioRequirementAudit.snapshot(cards: 3, groups: 2);
    expect(snapshot['productionApproved'], false);
    expect(snapshot['flutterTestsPassed'], false);
    expect(snapshot['cards'], 3);
    expect(
        (snapshot['requirements'] as List)
            .every((item) => (item as Map)['approved'] == false),
        isTrue);
  });
}
