import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Opt-in, end-to-end encrypted *design-only* snapshot. The password and AES
/// key never reach Firestore. Not an automatic conflict-resolving sync engine.
class StudioEncryptedDesignBackup {
  StudioEncryptedDesignBackup(
      {FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  static const format = 'smart-horizons-encrypted-studio';
  static const schemaVersion = 1;
  static const maxCipherBytes = 680000;
  static const iterations = 210000;

  static void _password(String value) {
    if (value.length < 12 || value.length > 128) {
      throw const FormatException('كلمة سر النسخة من 12 إلى 128 حرفًا.');
    }
  }

  static Future<SecretKey> _key(String passphrase, List<int> salt) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
          .deriveKeyFromPassword(password: passphrase, nonce: salt);

  static List<int> _randomBytes(int count) {
    final random = Random.secure();
    return List<int>.generate(count, (_) => random.nextInt(256));
  }

  static Future<String> encrypt(String designJson, String passphrase) async {
    _password(passphrase);
    if (utf8.encode(designJson).length > maxCipherBytes - 1500) {
      throw const FormatException(
          'حجم التصميم أكبر من سعة النسخ السحابي المشفر.');
    }
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final key = await _key(passphrase, salt);
    final box = await AesGcm.with256bits()
        .encrypt(utf8.encode(designJson), secretKey: key, nonce: nonce);
    final data = jsonEncode({
      'format': format,
      'version': schemaVersion,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'body': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes)
    });
    if (utf8.encode(data).length >= maxCipherBytes) {
      throw const FormatException('نسخة مشفرة أكبر من حد المستند السحابي.');
    }
    return data;
  }

  static Future<String> decrypt(String envelope, String passphrase) async {
    _password(passphrase);
    if (envelope.length > maxCipherBytes || envelope.isEmpty) {
      throw const FormatException('النسخة المشفرة تالفة أو كبيرة جدًا.');
    }
    final data = jsonDecode(envelope);
    if (data is! Map ||
        data['format'] != format ||
        data['version'] != schemaVersion ||
        data['iterations'] != iterations ||
        data['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        data['cipher'] != 'AES-256-GCM') {
      throw const FormatException('نسخة مشفرة بإصدار أو إعداد غير معتمد.');
    }
    try {
      final salt = base64Decode(data['salt'] as String);
      final nonce = base64Decode(data['nonce'] as String);
      final body = base64Decode(data['body'] as String);
      final tag = base64Decode(data['tag'] as String);
      if (salt.length != 16 ||
          nonce.length != 12 ||
          tag.length != 16 ||
          body.length > maxCipherBytes) {
        throw const FormatException('بيانات التشفير غير صالحة.');
      }
      final key = await _key(passphrase, salt);
      final bytes = await AesGcm.with256bits().decrypt(
          SecretBox(body, nonce: nonce, mac: Mac(tag)),
          secretKey: key);
      return utf8.decode(bytes);
    } catch (_) {
      throw const FormatException(
          'تعذر فك تشفير النسخة. تحقق من كلمة السر وسلامة النسخة.');
    }
  }

  User get _user {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('النسخ السحابي يتطلب حسابًا موثق البريد الإلكتروني.');
    }
    return user;
  }

  // Bind this operation instance to its first authenticated account, before
  // any encryption or network await. It cannot be retargeted on account switch.
  late final String _boundUid = _user.uid;
  String get accountUid {
    final uid = _boundUid;
    if (_user.uid != uid) throw StateError('academy_session_changed');
    return uid;
  }

  DocumentReference<Map<String, dynamic>> get _doc => _firestore
      .collection('users')
      .doc(accountUid)
      .collection('backups')
      .doc('studio_design_v1');

  /// Monotonic revision for opt-in cross-device backup. Legacy V5.74 files
  /// without a revision are revision zero. Caller must show the saved version
  /// before asking the user to overwrite it.
  Future<int> inspectRevision() async {
    final uid = accountUid;
    final snapshot = await _doc.get(const GetOptions(source: Source.server));
    if (accountUid != uid) throw StateError('academy_session_changed');
    if (!snapshot.exists) return 0;
    final data = snapshot.data();
    if (data?['ownerUid'] != uid || data?['schemaVersion'] != schemaVersion) {
      throw const FormatException('نسخة تصميم سحابية غير موثوقة.');
    }
    return validateRevision(data?['revision']);
  }

  static int validateRevision(Object? raw) {
    if (raw == null) return 0; // schema v1 legacy compatibility
    if (raw is! int || raw < 1 || raw >= 1000000000) {
      throw const FormatException('رقم إصدار النسخة السحابية غير صالح.');
    }
    return raw;
  }

  /// Optimistic concurrency: a second device cannot silently overwrite a
  /// revision changed since the user's confirmation. No auto-merge of cards.
  Future<void> upload(String designJson, String passphrase,
      {required int expectedRevision}) async {
    if (expectedRevision < 0 || expectedRevision >= 1000000000) {
      throw const FormatException('مراجعة النسخة السحابية مطلوبة.');
    }
    final uid = accountUid;
    final document = _doc;
    final encrypted = await encrypt(designJson, passphrase);
    if (accountUid != uid) throw StateError('academy_session_changed');
    await _firestore.runTransaction((transaction) async {
      if (accountUid != uid) throw StateError('academy_session_changed');
      final current = await transaction.get(document);
      if (accountUid != uid) throw StateError('academy_session_changed');
      final original = current.data();
      if (current.exists &&
          (original?['ownerUid'] != uid ||
              original?['schemaVersion'] != schemaVersion)) {
        throw const FormatException('نسخة سحابية غير موثوقة.');
      }
      final actualRevision =
          current.exists ? validateRevision(original?['revision']) : 0;
      if (actualRevision != expectedRevision) {
        throw StateError(
            'تعارض إصدار: تغيّرت النسخة من جهاز آخر. أعد المراجعة قبل الحفظ.');
      }
      transaction.set(document, {
        'payload': encrypted,
        'schemaVersion': schemaVersion,
        'ownerUid': uid,
        'revision': actualRevision + 1,
        'updatedAt': FieldValue.serverTimestamp()
      });
    });
    if (accountUid != uid) throw StateError('academy_session_changed');
  }

  /// A single consistent read supplies both revision and ciphertext.
  /// Using inspectRevision() and download() separately is unsafe when another
  /// device writes between those calls.
  Future<StudioCloudDesignSnapshot?> downloadSnapshot(String passphrase) async {
    final uid = accountUid;
    final snapshot = await _doc.get(const GetOptions(source: Source.server));
    if (accountUid != uid) throw StateError('academy_session_changed');
    if (!snapshot.exists) return null;
    final data = snapshot.data();
    if (data?['ownerUid'] != uid ||
        data?['schemaVersion'] != schemaVersion ||
        data?['payload'] is! String) {
      throw const FormatException('نسخة سحابية غير معتمدة.');
    }
    final revision = validateRevision(data?['revision']);
    final plain = await decrypt(data!['payload'] as String, passphrase);
    if (accountUid != uid) throw StateError('academy_session_changed');
    return StudioCloudDesignSnapshot(revision: revision, designJson: plain);
  }

  Future<String?> download(String passphrase) async =>
      (await downloadSnapshot(passphrase))?.designJson;
}

/// Immutable cloud snapshot. No plaintext or password is sent to Firestore.
class StudioCloudDesignSnapshot {
  const StudioCloudDesignSnapshot(
      {required this.revision, required this.designJson});
  final int revision;
  final String designJson;
}
