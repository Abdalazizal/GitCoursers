import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// Versioned, authenticated policy backup file. No password is sent to Firebase.
class PortablePolicyCipher {
  static const format = 'shca-policy-encrypted-v1';
  static const maxPlainBytes = 350000;
  static const maxFileBytes = 500000;
  static const iterations = 600000;
  static final _aad = utf8.encode(format);
  static void _password(String p) {
    if (p.length < 12 || p.length > 128) {
      throw const FormatException('كلمة المرور من 12 إلى 128 حرفًا');
    }
  }

  static Future<SecretKey> _key(String p, List<int> salt) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
          .deriveKeyFromPassword(password: p, nonce: salt);
  static List<int> _random(int n) {
    final r = Random.secure();
    return List.generate(n, (_) => r.nextInt(256));
  }

  static Map<String, dynamic> portable(Object? backup) {
    if (backup is! Map ||
        backup['institutionId'] is! String ||
        backup['id'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(backup['id'] as String) ||
        !const [1, 2].contains(backup['schema']) ||
        backup['settings'] is! Map) {
      throw const FormatException('نسخة السياسات غير صالحة');
    }
    return {
      'format': 'shca_policy_portable_v1',
      'schema': backup['schema'],
      'institutionId': backup['institutionId'],
      'id': backup['id'],
      'settings': backup['settings']
    };
  }

  static Future<String> encrypt(
      Map<String, dynamic> backup, String password) async {
    _password(password);
    final bytes = utf8.encode(jsonEncode(portable(backup)));
    if (bytes.length > maxPlainBytes) {
      throw const FormatException('النسخة أكبر من الحد');
    }
    final salt = _random(16), nonce = _random(12);
    final box = await AesGcm.with256bits().encrypt(bytes,
        secretKey: await _key(password, salt), nonce: nonce, aad: _aad);
    return jsonEncode({
      'format': format,
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'body': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes)
    });
  }

  static Future<Map<String, dynamic>> decrypt(
      String raw, String password, String institution) async {
    _password(password);
    if (utf8.encode(raw).length > maxFileBytes) {
      throw const FormatException('ملف أكبر من الحد');
    }
    final e = jsonDecode(raw);
    if (e is! Map || e.length != 5 || e['format'] != format) {
      throw const FormatException('صيغة غير معتمدة');
    }
    final salt = base64Decode(e['salt'] as String),
        nonce = base64Decode(e['nonce'] as String),
        body = base64Decode(e['body'] as String),
        tag = base64Decode(e['tag'] as String);
    if (salt.length != 16 ||
        nonce.length != 12 ||
        tag.length != 16 ||
        body.length > maxPlainBytes) {
      throw const FormatException('بيانات التشفير غير صالحة');
    }
    final plain = await AesGcm.with256bits().decrypt(
        SecretBox(body, nonce: nonce, mac: Mac(tag)),
        secretKey: await _key(password, salt),
        aad: _aad);
    final decoded = jsonDecode(utf8.decode(plain));
    if (decoded is! Map ||
        decoded.length != 5 ||
        decoded['format'] != 'shca_policy_portable_v1') {
      throw const FormatException('صيغة المحتوى غير معتمدة');
    }
    final result = portable(decoded);
    if (result['institutionId'] != institution) {
      throw const FormatException('النسخة تخص مؤسسة أخرى');
    }
    return result;
  }
}
