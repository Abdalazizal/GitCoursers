import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/offline_study_packs.dart';

Map<String, dynamic> validPack() => {
      'kind': OfflineStudyPacks.kind,
      'schemaVersion': 1,
      'id': 'P1',
      'title': 'حزمة',
      'createdAt': '2026-11-01T00:00:00.000Z',
      'archived': false,
      'lessons': [
        {
          'id': 'L0',
          'title': 'درس',
          'body': 'نص',
          'outcome': '',
          'description': '',
          'sourceRef': 'مرجع',
          'sourceVersion': '2026-11-01T00:00:00.000Z'
        },
      ],
      'attachments': <Map<String, dynamic>>[],
    };

void main() {
  test('oversize bytes are refused before parsing', () {
    // Zero bytes are valid UTF-8, so only the size check can refuse this input.
    final tooBig = Uint8List(OfflineStudyPacks.maxPackBytes + 1);
    expect(() => OfflineStudyPacks.decodeBytes(tooBig), throwsFormatException);
  });

  test('bytes that are not valid UTF-8 are refused with a clear message', () {
    // 0xC3 starts a two-byte sequence, but 0x28 is not a continuation byte.
    final malformed = Uint8List.fromList([0xC3, 0x28]);
    expect(
        () => OfflineStudyPacks.decodeBytes(malformed), throwsFormatException);
  });

  test('a valid pack in UTF-8 bytes is decoded with its identity', () {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(validPack())));
    final restored = OfflineStudyPacks.decodeBytes(bytes);
    expect(restored['id'], 'P1');
    expect(restored['lessons'], hasLength(1));
  });

  test('a valid UTF-8 body that is not a pack is refused by the pack checks',
      () {
    final bytes = Uint8List.fromList(utf8.encode('[]'));
    expect(() => OfflineStudyPacks.decodeBytes(bytes), throwsFormatException);
  });

  test('export file name uses the UTC millisecond timestamp', () {
    // 2026-11-01T00:00:00Z is day 20758 after the epoch: 20758 * 86400000 ms.
    expect(OfflineStudyPacks.exportFileName(DateTime.utc(2026, 11, 1)),
        'smart_horizons_study_1793491200000.json');
  });
}
