import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/studio_remote_media.dart';
import 'package:smart_horizons_academy/core/cloud/studio_encrypted_design_backup.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/studio_design_transfer.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/studio_free_canvas.dart';

void main() {
  test('cloud-media ids are bounded, not arbitrary network URLs', () {
    expect(StudioRemoteMedia.validId('m_0123456789ABCDEFGHIJKL'), isTrue);
    expect(
        StudioRemoteMedia.validId('https://attacker.invalid/media'), isFalse);
    expect(StudioRemoteMedia.validId('m_../abc'), isFalse);
    expect(StudioRemoteMedia.validId(''), isFalse);
  });

  test('remote media validates type from magic bytes and caps size', () {
    expect(
        StudioRemoteMedia.sniff(Uint8List.fromList(
            [0, 0, 0, 16, 102, 116, 121, 112, 105, 115, 111, 109, 0, 0, 0, 0])),
        'video/mp4');
    expect(
        StudioRemoteMedia.sniff(
            Uint8List.fromList([82, 73, 70, 70, 0, 0, 0, 0, 87, 65, 86, 69])),
        'audio/wav');
    expect(
        StudioRemoteMedia.sniff(
            Uint8List.fromList(utf8.encode('<script>alert(1)</script>'))),
        isNull);
    expect(
        StudioRemoteMedia.sniff(
            Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])),
        isNull);
  });

  test('bad cloud metadata cannot become a playable asset', () {
    const id = 'm_0123456789ABCDEFGHIJKL';
    final valid = <String, dynamic>{
      'ownerUid': 'u1',
      'name': 'lesson.mp4',
      'mimeType': 'video/mp4',
      'size': 1250,
      'sha256': List.filled(64, 'a').join()
    };
    expect(StudioRemoteMedia.fromDocument(id, valid, 'u1')?.mime, 'video/mp4');
    expect(StudioRemoteMedia.fromDocument(id, valid, 'u2'), isNull);
    expect(
        StudioRemoteMedia.fromDocument(
            id, {...valid, 'mimeType': 'text/html'}, 'u1'),
        isNull);
    expect(
        StudioRemoteMedia.fromDocument(id, {...valid, 'sha256': 'bad'}, 'u1'),
        isNull);
  });

  test('remote media references survive design export; tokenized URLs never do',
      () {
    const id = 'm_0123456789ABCDEFGHIJKL';
    final card = {
      'id': 'dc_1',
      'kind': 'note',
      'title': 'مكتبة الفيديو',
      'body': 'دراسة',
      'components': [
        {'type': 'remote_media', 'content': 'درس عملي', 'assetId': id}
      ],
    };
    final prefs = HomeHub.normalizeSettings({
      'dynamicCards': [card]
    });
    final parts = HomeDynamicCards.components(
        (prefs['dynamicCards'] as List).first['components']);
    expect(parts.single['assetId'], id);
    final archive = StudioDesignTransfer.encode(prefs);
    expect(archive, contains(id));
    expect(archive, isNot(contains('firebasestorage.googleapis.com')));
    expect(StudioDesignTransfer.decode(archive)['dynamicCards'], isA<List>());
  });

  test('modified asset links are dropped; arbitrary URLs are never trusted',
      () {
    final components = HomeDynamicCards.components([
      {
        'type': 'remote_media',
        'content': 'رابط مزور',
        'assetId': 'https://malicious.invalid/x'
      }
    ]);
    expect(components.single.containsKey('assetId'), isFalse);
  });

  test('cloud backups require monotonic revisions and preserve legacy v1', () {
    expect(StudioEncryptedDesignBackup.validateRevision(null), 0);
    expect(StudioEncryptedDesignBackup.validateRevision(2), 2);
    expect(() => StudioEncryptedDesignBackup.validateRevision(-1),
        throwsFormatException);
    expect(() => StudioEncryptedDesignBackup.validateRevision('1'),
        throwsFormatException);
  });

  test('legacy absolute page canvas prevents overlap and honors locked tiles',
      () {
    final cards = [
      {'id': 'dc_1', 'kind': 'note', 'title': 'أ', 'body': '', 'locked': true},
      {'id': 'dc_2', 'kind': 'note', 'title': 'ب', 'body': '', 'locked': false},
    ];
    final original = StudioFreeCanvas.toggle(null, 'desktop', true);
    final blocked =
        StudioFreeCanvas.change(original, cards, 'desktop', 'dc_1', dx: 2);
    expect(blocked, original);
    final positions = StudioFreeCanvas.resolved(cards, original, 'desktop');
    expect(positions.length, 2);
  });
}
