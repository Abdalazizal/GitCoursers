import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// External workspace archive; compatible with the offline Node verification tool.
/// Encryption does not make the supplied data authoritative or complete.
class WorkspaceBackupCipher {
  static const format = 'shca-workspace-encrypted-v1';
  static const maxPlainBytes = 40 * 1024 * 1024;
  static const maxFileBytes = 56 * 1024 * 1024;
  static final _aad = utf8.encode(format);
  static List<int> _random(int n) {
    final random = Random.secure();
    return List.generate(n, (_) => random.nextInt(256));
  }

  static Future<SecretKey> _key(String password, List<int> salt) {
    if (password.length < 12 || password.length > 128) {
      throw const FormatException('كلمة المرور من 12 إلى 128 حرفًا');
    }
    return Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 600000, bits: 256)
        .deriveKeyFromPassword(password: password, nonce: salt);
  }

  static void _validatePayload(String payload) {
    if (utf8.encode(payload).length > maxPlainBytes) {
      throw const FormatException('النسخة أكبر من الحد');
    }
    final v = jsonDecode(payload);
    if (v is! Map || v['schemaVersion'] != 3 || v['collections'] is! Map) {
      throw const FormatException('نسخة مساحة العمل غير صالحة');
    }
  }

  static Future<String> encrypt(
      String payload, String password, String? account) async {
    _validatePayload(payload);
    final plain =
        utf8.encode(jsonEncode({'account': account, 'payload': payload}));
    if (plain.length > maxPlainBytes) {
      throw const FormatException('النسخة أكبر من الحد');
    }
    final salt = _random(16), nonce = _random(12);
    final box = await AesGcm.with256bits().encrypt(plain,
        secretKey: await _key(password, salt), nonce: nonce, aad: _aad);
    return jsonEncode({
      'format': format,
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'body': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes)
    });
  }

  static Future<String> decrypt(
      String raw, String password, String? account) async {
    if (utf8.encode(raw).length > maxFileBytes) {
      throw const FormatException('الملف أكبر من الحد');
    }
    final v = jsonDecode(raw);
    if (v is! Map || v.length != 5 || v['format'] != format) {
      throw const FormatException('صيغة غير مدعومة');
    }
    final salt = base64Decode(v['salt'] as String),
        nonce = base64Decode(v['nonce'] as String),
        body = base64Decode(v['body'] as String),
        tag = base64Decode(v['tag'] as String);
    if (salt.length != 16 ||
        nonce.length != 12 ||
        tag.length != 16 ||
        body.length > maxPlainBytes) {
      throw const FormatException('بيانات تشفير غير صالحة');
    }
    final bytes = await AesGcm.with256bits().decrypt(
        SecretBox(body, nonce: nonce, mac: Mac(tag)),
        secretKey: await _key(password, salt),
        aad: _aad);
    final plain = jsonDecode(utf8.decode(bytes));
    if (plain is! Map ||
        plain.length != 2 ||
        !plain.containsKey('account') ||
        plain['account'] != account ||
        plain['payload'] is! String) {
      throw const FormatException('النسخة تخص حسابًا مختلفًا أو غير صالحة');
    }
    final payload = plain['payload'] as String;
    _validatePayload(payload);
    return payload;
  }
}
