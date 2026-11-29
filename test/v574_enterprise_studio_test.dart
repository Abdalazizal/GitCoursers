import 'dart:io';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/studio_component_canvas.dart';
import 'package:smart_horizons_academy/core/home/studio_design_transfer.dart';
import 'package:smart_horizons_academy/core/home/studio_media_library.dart';
import 'package:smart_horizons_academy/core/home/studio_accessibility_audit.dart';
import 'package:smart_horizons_academy/core/cloud/studio_cloud_metrics.dart';
import 'package:smart_horizons_academy/core/cloud/studio_role_policy.dart';
import 'package:smart_horizons_academy/core/cloud/studio_encrypted_design_backup.dart';
import 'package:smart_horizons_academy/features/home/widgets/studio_component_canvas_view.dart';

Map<String, dynamic> sampleCard() => {
      'id': 'dc_1',
      'kind': 'note',
      'title': 'لوحة الطالب',
      'body': 'دراسة',
      'components': [
        {'type': 'text', 'content': 'أ', 'fontScale': 0.75},
        {'type': 'text', 'content': 'ب'},
        {'type': 'action', 'content': ''},
      ],
    };

void main() {
  test(
      'component canvas positions are separated and deterministic for 3 viewports',
      () {
    final layouts = StudioComponentCanvas.normalize(null);
    for (final device in StudioComponentCanvas.devices) {
      final cells = StudioComponentCanvas.resolved(24, layouts, device);
      expect(cells.length, 24);
      expect(StudioComponentCanvas.bottom(24, layouts, device),
          lessThanOrEqualTo(8000));
      for (final a in cells.entries) {
        for (final b in cells.entries) {
          if (a.key >= b.key) continue;
          final x = a.value, y = b.value;
          final collision = x['x']! < y['x']! + y['w']! &&
              y['x']! < x['x']! + x['w']! &&
              x['y']! < y['y']! + y['h']! &&
              y['y']! < x['y']! + x['h']!;
          expect(collision, isFalse, reason: '$device ${a.key} ${b.key}');
        }
      }
    }
  });

  test('component movement is atomic and boundary safe', () {
    final basic = StudioComponentCanvas.toggle(null, 'phone', true);
    final initial = StudioComponentCanvas.resolved(2, basic, 'phone');
    final moved = StudioComponentCanvas.change(basic, 2, 'phone', 0, dy: 400);
    final after = StudioComponentCanvas.resolved(2, moved, 'phone');
    expect(after[0]!['y'], initial[0]!['y']! + 400);
    expect(
        StudioComponentCanvas.change(moved, 2, 'phone', 0, dx: -3000), moved);
    expect(
        StudioComponentCanvas.change(moved, 2, 'phone', 0,
            dx: 10, locked: true),
        moved);
    expect(StudioComponentCanvas.change(moved, 2, 'phone', 0, dy: -300), moved,
        reason: 'overlap with the next component must reject the entire edit');
  });

  test('invalid component canvas geometry is rejected at import', () {
    final baseline = HomeHub.normalizeSettings({
      'dynamicCards': [sampleCard()]
    });
    final canonical = StudioDesignTransfer.encode(baseline);
    final data = jsonDecode(canonical) as Map;
    final source = data['settings'] as Map;
    final card = (source['dynamicCards'] as List).first as Map;
    card['componentCanvasLayouts'] = {
      'phone': {
        'enabled': true,
        'rects': {
          '0': {'x': -1, 'y': 0, 'w': 300, 'h': 180}
        }
      }
    };
    final legacy = jsonEncode({
      'format': StudioDesignTransfer.format,
      'version': 1,
      'settings': source
    });
    expect(() => StudioDesignTransfer.decode(legacy), throwsFormatException);
    expect(StudioDesignTransfer.decode(canonical)['dynamicCards'], isA<List>());
  });

  testWidgets('component canvas shows visible items only', (tester) async {
    final parts = HomeDynamicCards.components(sampleCard()['components']);
    parts[1]['visible'] = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 350,
                child: StudioComponentCanvasView(
                    components: parts,
                    layouts: StudioComponentCanvas.toggle(null, 'phone', true),
                    device: 'phone',
                    builder: (part) => Text(part['content'] as String))))));
    expect(find.text('أ'), findsOneWidget);
    expect(find.text('ب'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('WCAG-oriented source preflight flags missing labels and tiny text', () {
    final findings = StudioAccessibilityAudit.inspect([sampleCard()]);
    final codes = findings.map((e) => e.code).toSet();
    expect(codes, contains('SMALL_COMPONENT_TEXT'));
    expect(codes, contains('MISSING_ACTION_LABEL'));
  });

  test('offline media signatures reject executable and unrecognized data', () {
    expect(StudioMediaLibrary.mime(Uint8List.fromList(List.filled(100, 0))),
        isNull);
    expect(
        StudioMediaLibrary.mime(
            Uint8List.fromList(utf8.encode('<svg onload="x">'))),
        isNull);
    expect(
        StudioMediaLibrary.mime(Uint8List.fromList([
          0x25,
          0x50,
          0x44,
          0x46,
          0x2d,
          0x31,
          0x2e,
          0x37,
          0x0a,
          0x25,
          0x25,
          0x45,
          0x4f,
          0x46
        ])),
        'application/pdf');
    // A real 24-byte 'ftyp' box: size, 'ftyp', major 'isom', minor, compat.
    final ftyp = [
      0,
      0,
      0,
      24,
      ...ascii.encode('ftypisom'),
      0,
      0,
      2,
      0,
      ...ascii.encode('isomiso2')
    ];
    expect(StudioMediaLibrary.mime(Uint8List.fromList(ftyp)), 'video/mp4');
    // Too short, or an unknown brand, is not accepted as MP4.
    expect(StudioMediaLibrary.mime(Uint8List.fromList(ftyp.sublist(0, 16))),
        isNull);
    expect(
        StudioMediaLibrary.mime(Uint8List.fromList([
          0,
          0,
          0,
          24,
          ...ascii.encode('ftypevil'),
          0,
          0,
          0,
          0,
          ...ascii.encode('evilevil')
        ])),
        isNull);
  });

  test('offline media catalog add / verified read / duplicate / deletion',
      () async {
    final folder = await Directory.systemTemp.createTemp('v574_studio_media_');
    Hive.init(folder.path);
    final box = await Hive.openBox<String>('studio_media_v574');
    final store = LocalStore.fromBox(box);
    try {
      final library = StudioMediaLibrary(store);
      final png = Uint8List.fromList(base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+iT1sAAAAASUVORK5CYII='));
      expect(StudioMediaLibrary.mime(png), 'image/png');
      final created = await library.add('lesson.png', png);
      expect(library.listing().length, 1);
      expect(await library.readVerified(created['id'] as String), png);
      await expectLater(library.add('copy.png', png), throwsFormatException);
      await library.remove(created['id'] as String);
      expect(library.listing(), isEmpty);
    } finally {
      await store.close();
      await folder.delete(recursive: true);
    }
  });

  test('cloud metrics deny unowned, expired, invented and invalid values', () {
    final now = DateTime.utc(2026, 11, 19, 11);
    final valid = <String, dynamic>{
      'ownerUid': 'uid1',
      'schemaVersion': 1,
      'updatedAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 5))),
      'tasksCount': 9
    };
    expect(
        StudioCloudMetrics.parse(valid, 'cloud_tasks', 'uid1', now)?.value, 9);
    expect(StudioCloudMetrics.parse(valid, 'cloud_tasks', 'uid2', now), isNull);
    expect(StudioCloudMetrics.parse(valid, 'fake_source', 'uid1', now), isNull);
    expect(
        StudioCloudMetrics.parse(
            {...valid, 'tasksCount': -3}, 'cloud_tasks', 'uid1', now),
        isNull);
    expect(
        StudioCloudMetrics.parse({
          ...valid,
          'updatedAt':
              Timestamp.fromDate(now.subtract(const Duration(hours: 36)))
        }, 'cloud_tasks', 'uid1', now),
        isNull);
  });

  test(
      'institution capability matrix denies missing claims and students editing',
      () {
    final none = StudioRolePolicy.fromClaims(
        {'role': 'admin', 'institutionId': 'different'}, 'school');
    expect(StudioRolePolicy.allowed(none, StudioInstitutionAction.view), false);
    final student = StudioRolePolicy.fromClaims(
        {'role': 'student', 'institutionId': 'school'}, 'school');
    final teacher = StudioRolePolicy.fromClaims(
        {'role': 'teacher', 'institutionId': 'school'}, 'school');
    final admin = StudioRolePolicy.fromClaims(
        {'role': 'admin', 'institutionId': 'school'}, 'school');
    expect(
        StudioRolePolicy.allowed(student, StudioInstitutionAction.view), true);
    expect(StudioRolePolicy.allowed(student, StudioInstitutionAction.create),
        false);
    expect(StudioRolePolicy.allowed(teacher, StudioInstitutionAction.create),
        true);
    expect(StudioRolePolicy.allowed(teacher, StudioInstitutionAction.removeAny),
        false);
    expect(StudioRolePolicy.allowed(admin, StudioInstitutionAction.removeAny),
        true);
  });

  test(
      'encrypted design backup authenticates ciphertext and wrong passphrase fails',
      () async {
    final data = jsonEncode({'format': 'test', 'payload': 'تعليمي'});
    final encrypted = await StudioEncryptedDesignBackup.encrypt(
        data, 'secret-strong-passphrase');
    expect(encrypted, isNot(contains('تعليمي')));
    expect(
        await StudioEncryptedDesignBackup.decrypt(
            encrypted, 'secret-strong-passphrase'),
        data);
    await expectLater(
        StudioEncryptedDesignBackup.decrypt(encrypted, 'wrong-password-123'),
        throwsFormatException);
    await expectLater(StudioEncryptedDesignBackup.encrypt(data, 'short'),
        throwsFormatException);
  });
}
