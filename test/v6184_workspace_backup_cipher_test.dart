import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/storage/workspace_backup_cipher.dart';

void main() {
  const source =
      '{"schemaVersion":3,"collections":{"notes":[{"id":"a","title":"علم"}]}}';
  const password = 'test-password-123';
  test('encrypted external backup roundtrip and scope mismatch', () async {
    final encrypted =
        await WorkspaceBackupCipher.encrypt(source, password, 'account-a');
    expect(encrypted, isNot(contains('account-a')));
    expect(
        await WorkspaceBackupCipher.decrypt(encrypted, password, 'account-a'),
        source);
    await expectLater(
        WorkspaceBackupCipher.decrypt(encrypted, password, 'account-b'),
        throwsFormatException);
  });
  test('wrong password and corrupted authentication tag fail', () async {
    final encrypted =
        await WorkspaceBackupCipher.encrypt(source, password, null);
    await expectLater(
        WorkspaceBackupCipher.decrypt(encrypted, 'different-password', null),
        throwsA(anything));
    final envelope = jsonDecode(encrypted) as Map;
    envelope['tag'] = base64Encode(List.filled(16, 0));
    await expectLater(
        WorkspaceBackupCipher.decrypt(jsonEncode(envelope), password, null),
        throwsA(anything));
  });
  test('invalid schema fails before encryption', () async {
    await expectLater(WorkspaceBackupCipher.encrypt('{}', password, null),
        throwsFormatException);
  });
}
