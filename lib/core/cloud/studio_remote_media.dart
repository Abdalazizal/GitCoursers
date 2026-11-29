import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// User-private, cloud-backed, resumable-by-SDK uploads. Bytes are bounded to
/// 30 MiB and never saved in Hive or included in the card-design JSON.
/// A URL is obtained only at playback time; it is a bearer URL and must not
/// be persisted, shared or logged. Publishing requires a separate workflow.
class StudioRemoteMedia {
  StudioRemoteMedia(
      {FirebaseAuth? auth, FirebaseFirestore? db, FirebaseStorage? storage})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  static const maxBytes = 30 * 1024 * 1024;
  static final _idPattern = RegExp(r'^m_[A-Za-z0-9_-]{22}$');
  static const allowed = <String>{
    'image/png',
    'image/jpeg',
    'application/pdf',
    'audio/mpeg',
    'audio/wav',
    'video/mp4',
  };

  static bool validId(Object? id) => id is String && _idPattern.hasMatch(id);
  static String? sniff(Uint8List b) {
    if (b.length < 12 || b.length > maxBytes) return null;
    bool at(int offset, List<int> signature) =>
        b.length >= offset + signature.length &&
        List.generate(signature.length, (i) => b[i + offset] == signature[i])
            .every((equal) => equal);
    if (at(0, [137, 80, 78, 71, 13, 10, 26, 10]) &&
        at(12, [73, 72, 68, 82]) &&
        at(b.length - 12, [0, 0, 0, 0, 73, 69, 78, 68])) {
      return 'image/png';
    }
    if (at(0, [255, 216, 255]) && at(b.length - 2, [255, 217])) {
      return 'image/jpeg';
    }
    if (at(0, [37, 80, 68, 70, 45]) &&
        String.fromCharCodes(b.sublist(b.length > 1024 ? b.length - 1024 : 0))
            .contains('%%EOF')) {
      return 'application/pdf';
    }
    if (at(0, [73, 68, 51]) || (b[0] == 255 && (b[1] & 224) == 224)) {
      return 'audio/mpeg';
    }
    if (at(0, [82, 73, 70, 70]) && at(8, [87, 65, 86, 69])) return 'audio/wav';
    if (at(4, [102, 116, 121, 112]) && b.length >= 16) return 'video/mp4';
    return null;
  }

  User get _owner {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('تتطلب الوسائط السحابية حسابًا ببريد موثّق.');
    }
    return user;
  }

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      _db.collection('users').doc(uid).collection('studio_media');
  Reference _object(String uid, String id) =>
      _storage.ref('studio_media/$uid/$id');

  static String _newId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    var bits = 0;
    var count = 0;
    final out = StringBuffer('m_');
    for (final byte in bytes) {
      bits = (bits << 8) | byte;
      count += 8;
      while (count >= 6) {
        count -= 6;
        out.write(alphabet[(bits >> count) & 63]);
      }
      bits &= (1 << count) - 1;
    }
    if (count > 0) out.write(alphabet[(bits << (6 - count)) & 63]);
    return out.toString();
  }

  /// Uploads the object first, then publishes its metadata. On publication
  /// failure the object is best-effort deleted. No account data is modified.
  Future<String> upload(String filename, Uint8List bytes) async {
    final owner = _owner;
    final mime = sniff(bytes);
    final label = filename.replaceAll(RegExp(r'[/\\\x00-\x1f]'), '_').trim();
    if (mime == null || label.isEmpty || label.length > 100) {
      throw const FormatException('صيغة غير مدعومة أو ملف يتجاوز 30 ميجابايت.');
    }
    final id = _newId();
    final hash = await Sha256().hash(bytes);
    final fingerprint =
        hash.bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    final object = _object(owner.uid, id);
    await object.putData(
        bytes,
        SettableMetadata(
            contentType: mime,
            customMetadata: {'ownerUid': owner.uid, 'sha256': fingerprint}));
    try {
      await _collection(owner.uid).doc(id).set({
        'ownerUid': owner.uid,
        'name': label,
        'mimeType': mime,
        'size': bytes.length,
        'sha256': fingerprint,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      try {
        await object.delete();
      } catch (_) {/* orphan reconciled by admin cleanup */}
      rethrow;
    }
    return id;
  }

  static StudioRemoteMediaItem? fromDocument(
      String id, Map<String, dynamic>? map, String expectedOwner) {
    if (!validId(id) ||
        map == null ||
        map['ownerUid'] != expectedOwner ||
        map['name'] is! String ||
        (map['name'] as String).trim().isEmpty ||
        (map['name'] as String).length > 100 ||
        !allowed.contains(map['mimeType']) ||
        map['size'] is! int ||
        map['size'] < 12 ||
        map['size'] > maxBytes ||
        map['sha256'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(map['sha256'] as String)) {
      return null;
    }
    return StudioRemoteMediaItem(
        id: id,
        name: map['name'] as String,
        mime: map['mimeType'] as String,
        bytes: map['size'] as int);
  }

  /// Paginated inventory. A single 80-document query previously hid later
  /// assets without warning. The explicit 480-document cap prevents an
  /// unbounded Firebase billing/read loop; excess inventory fails closed.
  Future<List<StudioRemoteMediaItem>> list() async {
    final owner = _owner;
    const pageSize = 80;
    const maxInventory = 480;
    DocumentSnapshot<Map<String, dynamic>>? last;
    final items = <StudioRemoteMediaItem>[];
    var scanned = 0;
    while (true) {
      Query<Map<String, dynamic>> query =
          _collection(owner.uid).orderBy(FieldPath.documentId).limit(pageSize);
      if (last != null) query = query.startAfterDocument(last);
      final result = await query.get();
      if (result.docs.isEmpty) break;
      scanned += result.docs.length;
      if (scanned > maxInventory) {
        throw StateError('عدد الوسائط أكبر من سعة القائمة المسموحة. '
            'استخدم أرشفة الوسائط قبل المتابعة.');
      }
      for (final doc in result.docs) {
        final entry = fromDocument(doc.id, doc.data(), owner.uid);
        if (entry != null) items.add(entry);
      }
      if (result.docs.length < pageSize) break;
      last = result.docs.last;
    }
    return items;
  }

  Future<StudioRemoteMediaItem> get(String id) async {
    if (!validId(id)) throw const FormatException('معرّف الوسيط غير صالح.');
    final owner = _owner;
    final doc = await _collection(owner.uid).doc(id).get();
    final item = fromDocument(id, doc.data(), owner.uid);
    if (item == null) {
      throw const FormatException('الوسيط محذوف أو غير مصرح به.');
    }
    return item;
  }

  Future<Uri> playbackUri(String id) async {
    final owner = _owner;
    await get(id); // checks user ownership and metadata before exposing URL
    return Uri.parse(await _object(owner.uid, id).getDownloadURL());
  }

  Future<void> remove(String id) async {
    final owner = _owner;
    await get(id);
    await _object(owner.uid, id).delete();
    await _collection(owner.uid).doc(id).delete();
  }
}

class StudioRemoteMediaItem {
  const StudioRemoteMediaItem(
      {required this.id,
      required this.name,
      required this.mime,
      required this.bytes});
  final String id;
  final String name;
  final String mime;
  final int bytes;
}
