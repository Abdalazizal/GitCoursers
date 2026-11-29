import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../storage/backup_codec.dart';

/// Opt-in account-scoped snapshot. An observed remote payload is the CAS
/// baseline; no write is allowed after a different revision has appeared.
class CloudBackupService {
  CloudBackupService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const int maxPayloadBytes = 700000;
  User get verifiedUser {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('يلزم حساب مؤكد البريد');
    }
    return user;
  }

  void assertAccount(String uid) {
    if (verifiedUser.uid != uid) throw StateError('academy_session_changed');
  }

  DocumentReference<Map<String, dynamic>> _document(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .collection('backups')
      .doc('workspace_v3');
  static String? checkedPayload(Map<String, dynamic>? row, String uid) {
    if (row == null) return null;
    final value = row['payload'];
    if (row['ownerUid'] != uid ||
        row['schemaVersion'] != WorkspaceBackupCodec.schemaVersion ||
        value is! String ||
        utf8.encode(value).length >= maxPayloadBytes) {
      throw const FormatException('نسخة سحابية غير صالحة');
    }
    return value;
  }

  Future<void> upload(String jsonPayload,
      {required String uid, required String? expectedPayload}) async {
    assertAccount(uid);
    final parsed = jsonDecode(jsonPayload);
    if (parsed is! Map ||
        parsed['schemaVersion'] != WorkspaceBackupCodec.schemaVersion ||
        parsed['collections'] is! Map ||
        utf8.encode(jsonPayload).length >= maxPayloadBytes) {
      throw const FormatException('نسخة غير مدعومة أو كبيرة جدًا');
    }
    final ref = _document(uid);
    await _firestore.runTransaction((tx) async {
      assertAccount(uid);
      final current = await tx.get(ref);
      assertAccount(uid);
      if (checkedPayload(current.data(), uid) != expectedPayload) {
        throw StateError('تغيرت النسخة السحابية؛ أعد المعاينة');
      }
      if (expectedPayload == jsonPayload) return;
      tx.set(ref, {
        'payload': jsonPayload,
        'schemaVersion': WorkspaceBackupCodec.schemaVersion,
        'updatedAt': FieldValue.serverTimestamp(),
        'ownerUid': uid
      });
    });
    assertAccount(uid);
  }

  Future<String?> download({required String uid}) async {
    assertAccount(uid);
    final snapshot =
        await _document(uid).get(const GetOptions(source: Source.server));
    assertAccount(uid);
    return checkedPayload(snapshot.data(), uid);
  }
}
