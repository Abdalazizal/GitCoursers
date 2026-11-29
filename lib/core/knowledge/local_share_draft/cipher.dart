import '../../serialization/bounded_json.dart';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'snapshot.dart';

class LocalShareDraftCipher {
  LocalShareDraftCipher._(this._key, this.salt, this.uid, this.share);
  static const format = 'shca-local-share-draft-v1',
      maxPlain = 1500000,
      maxEnvelope = 2100000;
  final SecretKey _key;
  final List<int> salt;
  final String uid, share;
  static final _algorithm = AesGcm.with256bits();
  static List<int> _random(int n) {
    final random = Random.secure();
    return List<int>.generate(n, (_) => random.nextInt(256));
  }

  List<int> get _aad => utf8.encode(jsonEncode([format, uid, share]));
  static Map<String, dynamic> envelope(String raw) {
    if (raw.isEmpty || raw.length > maxEnvelope) {
      throw const FormatException('حجم المسودة المشفرة غير صالح.');
    }
    final v = BoundedJson.decode(raw,
        maxBytes: maxEnvelope, maxDepth: 3, maxNodes: 20);
    if (v is! Map<String, dynamic> ||
        v.length != 5 ||
        v['format'] != format ||
        ['salt', 'nonce', 'body', 'tag'].any((k) => v[k] is! String)) {
      throw const FormatException('صيغة المسودة المشفرة غير صالحة.');
    }
    for (final e in {'salt': 16, 'nonce': 12, 'tag': 16}.entries) {
      if (base64Decode(v[e.key] as String).length != e.value) {
        throw const FormatException('بيانات التشفير غير صالحة.');
      }
    }
    final body = base64Decode(v['body'] as String);
    if (body.isEmpty || body.length > maxPlain) {
      throw const FormatException('حجم النص المشفر غير صالح.');
    }
    return v;
  }

  static Future<LocalShareDraftCipher> derive(
      String password, String uid, String share,
      {String? existing}) async {
    if (password.length < 12 ||
        password.length > 128 ||
        uid.isEmpty ||
        share.isEmpty) {
      throw const FormatException(
          'كلمة المرور من 12 إلى 128 حرفًا والحساب مطلوب.');
    }
    final salt = existing == null
        ? _random(16)
        : base64Decode(envelope(existing)['salt'] as String);
    final key =
        await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 600000, bits: 256)
            .deriveKeyFromPassword(password: password, nonce: salt);
    return LocalShareDraftCipher._(key, List.unmodifiable(salt), uid, share);
  }

  Future<String> seal(LocalShareDraftSnapshot snapshot) async {
    final plain = utf8.encode(
        jsonEncode(LocalShareDraftSnapshot.parse(snapshot.toJson()).toJson()));
    if (plain.length > maxPlain) {
      throw const FormatException('المسودة أكبر من حد الترميز.');
    }
    final b = await _algorithm.encrypt(plain,
        secretKey: _key, nonce: _random(12), aad: _aad);
    return jsonEncode({
      'format': format,
      'salt': base64Encode(salt),
      'nonce': base64Encode(b.nonce),
      'body': base64Encode(b.cipherText),
      'tag': base64Encode(b.mac.bytes)
    });
  }

  Future<LocalShareDraftSnapshot> open(String raw) async {
    final v = envelope(raw);
    if (v['salt'] != base64Encode(salt)) {
      throw const FormatException('تغيرت المسودة المشفرة.');
    }
    final plain = await _algorithm.decrypt(
        SecretBox(base64Decode(v['body'] as String),
            nonce: base64Decode(v['nonce'] as String),
            mac: Mac(base64Decode(v['tag'] as String))),
        secretKey: _key,
        aad: _aad);
    return LocalShareDraftSnapshot.parse(BoundedJson.decode(utf8.decode(plain),
        maxBytes: maxPlain, maxDepth: 3, maxNodes: 30));
  }
}
