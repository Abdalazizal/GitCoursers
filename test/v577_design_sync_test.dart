import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/studio_design_sync.dart';
import 'package:smart_horizons_academy/core/home/studio_design_transfer.dart';

void main() {
  Map<String, dynamic> card(String id, String text) => {
        'id': id,
        'title': text,
        'body': '',
        'kind': 'note',
        'components': <dynamic>[]
      };
  test('merges independent changes of different settings', () {
    final base = <String, dynamic>{'layoutGap': 12, 'layoutColumns': 2};
    final left = {...base, 'layoutGap': 18};
    final right = {...base, 'layoutColumns': 3};
    final merged =
        StudioDesignSync.merge(baseline: base, local: left, remote: right);
    expect(merged.conflicts, isEmpty);
    expect(merged.settings['layoutGap'], 18);
    expect(merged.settings['layoutColumns'], 3);
  });
  test('same setting changed concurrently is conflict', () {
    final r = StudioDesignSync.merge(
        baseline: {'layoutGap': 12},
        local: {'layoutGap': 16},
        remote: {'layoutGap': 22});
    expect(r.safeToApply, isFalse);
    expect(r.conflicts, contains('layoutGap'));
  });
  test('independent card edits are merged by stable IDs', () {
    final base = {
      'dynamicCards': [card('dc_1', 'A'), card('dc_2', 'B')]
    };
    final left = {
      'dynamicCards': [card('dc_1', 'Changed A'), card('dc_2', 'B')]
    };
    final right = {
      'dynamicCards': [card('dc_1', 'A'), card('dc_2', 'Changed B')]
    };
    final r =
        StudioDesignSync.merge(baseline: base, local: left, remote: right);
    expect(r.safeToApply, isTrue);
    final cards = r.settings['dynamicCards'] as List;
    expect(cards[0]['title'], 'Changed A');
    expect(cards[1]['title'], 'Changed B');
  });
  test('same card edits remain blocked, never overwritten', () {
    final r = StudioDesignSync.merge(baseline: {
      'dynamicCards': [card('dc_1', 'old')]
    }, local: {
      'dynamicCards': [card('dc_1', 'loc')]
    }, remote: {
      'dynamicCards': [card('dc_1', 'rem')]
    });
    expect(r.conflicts, contains('dynamicCards/dc_1'));
  });
  test('deletion versus modification is a conflict', () {
    final r = StudioDesignSync.merge(baseline: {
      'dynamicCards': [card('dc_1', 'old')]
    }, local: {
      'dynamicCards': []
    }, remote: {
      'dynamicCards': [card('dc_1', 'rem')]
    });
    expect(r.conflicts, contains('dynamicCards/dc_1'));
  });
  test('unrelated academic fields never enter sync', () {
    expect(
        () => StudioDesignSync.merge(
            baseline: {}, local: {'grades': []}, remote: {}),
        throwsFormatException);
  });
  test('anchor must contain owner for account isolation', () {
    final text = StudioDesignTransfer.encode({'layoutGap': 12});
    expect(StudioDesignSync.anchor({'revision': 1, 'design': text}), isNull);
    expect(
        StudioDesignSync.anchor(
            {'revision': 1, 'design': text, 'ownerUid': '../other'}),
        isNull);
  });
  test('anchor rejects unsupported version, malformed or oversized data', () {
    final text = StudioDesignTransfer.encode({'layoutGap': 12});
    expect(
        StudioDesignSync.anchor(
            {'revision': 1, 'design': text, 'ownerUid': 'student01'}),
        isNotNull);
    expect(
        StudioDesignSync.anchor(
            {'revision': -1, 'design': text, 'ownerUid': 'student01'}),
        isNull);
    expect(
        StudioDesignSync.anchor(
            {'revision': 1, 'design': 'untrusted', 'ownerUid': 'student01'}),
        isNull);
    expect(
        StudioDesignSync.anchor(
            {'revision': 1, 'design': 'x' * 680001, 'ownerUid': 'student01'}),
        isNull);
  });
}
