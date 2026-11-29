import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/portable_policy_cipher.dart';

void main() {
  final backup = {
    'id': List.filled(64, 'a').join(),
    'schema': 2,
    'institutionId': 'school_01',
    'settings': {
      'assistant': {'dailyLimit': 10}
    },
    'actor': 'private'
  };
  const password = 'a long passphrase 123';
  test(
      'encrypted external file roundtrips, actor excluded, wrong institution denied',
      () async {
    final raw = await PortablePolicyCipher.encrypt(backup, password);
    expect(raw, isNot(contains('school_01')));
    final restored =
        await PortablePolicyCipher.decrypt(raw, password, 'school_01');
    expect(restored, PortablePolicyCipher.portable(backup));
    expect(restored.containsKey('actor'), false);
    await expectLater(PortablePolicyCipher.decrypt(raw, password, 'school_02'),
        throwsFormatException);
  }, timeout: const Timeout(Duration(minutes: 2)));
  test('wrong password and tampered authentication tag fail', () async {
    final raw = await PortablePolicyCipher.encrypt(backup, password);
    await expectLater(
        PortablePolicyCipher.decrypt(raw, 'incorrect passphrase', 'school_01'),
        throwsA(anything));
    final e = jsonDecode(raw) as Map;
    final bytes = base64Decode(e['tag'] as String);
    bytes[0] ^= 1;
    e['tag'] = base64Encode(bytes);
    await expectLater(
        PortablePolicyCipher.decrypt(jsonEncode(e), password, 'school_01'),
        throwsA(anything));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
