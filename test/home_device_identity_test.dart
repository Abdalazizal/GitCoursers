import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_device_identity.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';

void main() {
  test('a created identity is 32 hex characters and keeps its platform', () {
    final id = HomeDeviceIdentity.create(Random(7), 'android');
    expect(id['deviceId']!.length, 32);
    expect(RegExp(r'^[a-f0-9]{32}$').hasMatch(id['deviceId']!), isTrue);
    expect(id['platform'], 'android');
    expect(HomeDeviceIdentity.create(Random(7), 'android'), id);
    expect(() => HomeDeviceIdentity.create(Random(1), 'ios'),
        throwsFormatException);
  });

  test('a damaged stored identity is ignored, a valid one is read', () {
    expect(
        HomeDeviceIdentity.fromRecords([
          {'deviceId': 'not hex', 'platform': 'web'}
        ]),
        isNull);
    expect(
        HomeDeviceIdentity.fromRecords([
          {'deviceId': 'abcdef0123456789', 'platform': 'tv'}
        ]),
        isNull);
    final ok = HomeDeviceIdentity.fromRecords([
      {'deviceId': 'abcdef0123456789', 'platform': 'web'}
    ]);
    expect(ok, {'deviceId': 'abcdef0123456789', 'platform': 'web'});
  });

  test('labels and short identifiers for display', () {
    expect(HomeDeviceIdentity.platformLabel('android'), 'أندرويد');
    expect(HomeDeviceIdentity.platformLabel(null), 'غير معروف');
    expect(HomeDeviceIdentity.shortId('abcdef0123456789'), 'abcdef01');
    expect(HomeDeviceIdentity.shortId(null), '');
  });

  test('journal entries carry the device when one is given, and stay valid',
      () {
    final now = DateTime.utc(2026, 11, 16, 12);
    final before = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مراجعة',
        'date': '2026-11-14',
        'minutes': 30,
        'done': false
      },
    ];
    final after = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مراجعة',
        'date': '2026-11-18',
        'minutes': 30,
        'done': false
      },
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: before,
        updated: after,
        existing: [],
        now: now,
        device: {'deviceId': 'abcdef0123456789', 'platform': 'web'});
    expect(journal.single['deviceId'], 'abcdef0123456789');
    expect(journal.single['platform'], 'web');
    expect(HomeEventLog.validate(journal), isEmpty);
    final plain = HomeEventLog.forPlanChange(
        previous: before, updated: after, existing: [], now: now);
    expect(plain.single.containsKey('deviceId'), isFalse);
  });
}
