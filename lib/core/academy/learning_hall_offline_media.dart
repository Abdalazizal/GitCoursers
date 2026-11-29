import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math';
import 'package:crypto/crypto.dart' as digest;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Private device cache. This is NOT DRM or a substitute for a signed server lease.
/// A server-verified, short-lived entitlement must be supplied by the caller.
class LearningHallOfflineMedia {
  LearningHallOfflineMedia({http.Client? client})
      : _client = client ?? http.Client();
  http.Client _client;
  bool _cancelRequested = false;

  /// Abort the active HTTP request. Authenticated partial frames remain resumable.
  void pauseTransfer() {
    _cancelRequested = true;
    _client.close();
    _client = http.Client();
  }

  static const maxItemBytes = 96 * 1024 * 1024;
  static const maxLibraryBytes = 384 * 1024 * 1024;
  static const _storage = FlutterSecureStorage();
  static final _cipher = AesGcm.with256bits();

  /// Remove abandoned plaintext after a process crash. Only our own prefix is touched.
  Future<int> cleanupAbandonedPlaintext() async {
    final temp = await getTemporaryDirectory();
    var removed = 0;
    await for (final entity in temp.list(followLinks: false)) {
      if (entity is! File ||
          !entity.uri.pathSegments.last.startsWith('lh_') ||
          !entity.path.endsWith('.mp4')) {
        continue;
      }
      final stat = await entity.stat();
      if (DateTime.now().difference(stat.modified) >
          const Duration(minutes: 5)) {
        await entity.delete();
        removed++;
      }
    }
    return removed;
  }

  /// Encrypted resumable staging. Every frame is AES-GCM authenticated, with
  /// [4-byte plaintext length][12-byte nonce][16-byte MAC][ciphertext].
  /// No unencrypted video bytes are written to the resumable cache.
  Future<int> _validatedPartialLength(
      File file, SecretKey key, String id) async {
    if (!await file.exists()) return 0;
    final handle = await file.open();
    var total = 0;
    try {
      final size = await handle.length();
      while (await handle.position() < size) {
        final header = await handle.read(32);
        if (header.length != 32) throw const FormatException('truncated_frame');
        final count = ByteData.sublistView(Uint8List.fromList(header), 0, 4)
            .getUint32(0, Endian.big);
        if (count == 0 || count > 1024 * 1024 || total + count > maxItemBytes) {
          throw const FormatException('invalid_frame');
        }
        final data = await handle.read(count);
        if (data.length != count) {
          throw const FormatException('truncated_frame');
        }
        final plain = await _cipher.decrypt(
            SecretBox(data,
                nonce: header.sublist(4, 16), mac: Mac(header.sublist(16, 32))),
            secretKey: key,
            aad: utf8.encode('$id:$total'));
        if (plain.length != count) {
          throw const FormatException('invalid_frame_size');
        }
        total += count;
      }
    } finally {
      await handle.close();
    }
    return total;
  }

  Future<void> _appendEncrypted(
      File file, SecretKey key, String id, int offset, List<int> chunk) async {
    final nonce = _cipher.newNonce();
    final box = await _cipher.encrypt(chunk,
        secretKey: key, nonce: nonce, aad: utf8.encode('$id:$offset'));
    final header = ByteData(4)..setUint32(0, chunk.length, Endian.big);
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.writeFrom(header.buffer.asUint8List());
      await handle.writeFrom(box.nonce);
      await handle.writeFrom(box.mac.bytes);
      await handle.writeFrom(box.cipherText);
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  Future<List<int>> _decryptPartial(File file, SecretKey key, String id) async {
    final handle = await file.open();
    final out = BytesBuilder(copy: false);
    var offset = 0;
    try {
      final size = await handle.length();
      while (await handle.position() < size) {
        final header = await handle.read(32);
        if (header.length != 32) throw const FormatException('truncated_frame');
        final count = ByteData.sublistView(Uint8List.fromList(header), 0, 4)
            .getUint32(0, Endian.big);
        if (count == 0 ||
            count > 1024 * 1024 ||
            offset + count > maxItemBytes) {
          throw const FormatException('invalid_frame');
        }
        final ciphertext = await handle.read(count);
        if (ciphertext.length != count) {
          throw const FormatException('truncated_frame');
        }
        final plain = await _cipher.decrypt(
            SecretBox(ciphertext,
                nonce: header.sublist(4, 16), mac: Mac(header.sublist(16, 32))),
            secretKey: key,
            aad: utf8.encode('$id:$offset'));
        out.add(plain);
        offset += count;
      }
    } finally {
      await handle.close();
    }
    return out.takeBytes();
  }

  /// Explicitly abandon a partial transfer; does not affect completed lessons.
  Future<void> cancelPartial(
      {required String uid,
      required String lessonId,
      required String sourceVersion}) async {
    final dir = await _folder();
    final id = identifier(uid, lessonId, sourceVersion);
    for (final suffix in ['pending', 'partial.json']) {
      final f = File('${dir.path}/$id.$suffix');
      if (await f.exists()) await f.delete();
    }
  }

  static String identifier(
          String userId, String lessonId, String sourceVersion) =>
      digest.sha256
          .convert(utf8.encode('$userId|$lessonId|$sourceVersion'))
          .toString();

  Future<Directory> _folder() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/learning_hall_private');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<SecretKey> _key(String uid) async {
    final slot = 'learning_hall_offline_key_v1_$uid';
    var encoded = await _storage.read(key: slot);
    if (encoded == null) {
      final bytes = List<int>.generate(32, (_) => 0);
      final random = Random.secure();
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = random.nextInt(256);
      }
      encoded = base64Encode(bytes);
      await _storage.write(key: slot, value: encoded);
    }
    final bytes = base64Decode(encoded);
    if (bytes.length != 32) throw StateError('invalid_device_key');
    return SecretKey(bytes);
  }

  /// Caller must obtain the expiry from a verified backend entitlement, never
  /// from an untrusted lesson field. This cache cannot enforce instant offline revocation.
  Future<void> download(
      {required String uid,
      required String lessonId,
      required String sourceVersion,
      required Uri url,
      required DateTime verifiedExpiry,
      required String expectedSha256,
      required int expectedBytes,
      void Function(int, int?)? progress}) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedSha256) ||
        expectedBytes <= 0 ||
        expectedBytes > maxItemBytes ||
        uid.isEmpty ||
        lessonId.isEmpty ||
        sourceVersion.isEmpty ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        !verifiedExpiry.isAfter(DateTime.now().toUtc()) ||
        verifiedExpiry.difference(DateTime.now().toUtc()) >
            const Duration(days: 7)) {
      throw ArgumentError('offline_entitlement_or_url_invalid');
    }
    _cancelRequested = false;
    final dir = await _folder();
    final id = identifier(uid, lessonId, sourceVersion);
    final pending = File('${dir.path}/$id.pending');
    final partialMeta = File('${dir.path}/$id.partial.json');
    final encrypted = File('${dir.path}/$id.enc');
    final meta = File('${dir.path}/$id.json');
    var finished = false;
    final key = await _key(uid);
    try {
      // Resume only if the original URL and entitlement match. A changed URL
      // or expired lease must never inherit bytes from an older request.
      var offset = 0;
      String? etag;
      if (await pending.exists() && await partialMeta.exists()) {
        try {
          final row = jsonDecode(await partialMeta.readAsString())
              as Map<String, dynamic>;
          if (row['url'] == url.toString() &&
              row['expiresAt'] == verifiedExpiry.toUtc().toIso8601String() &&
              row['sha256'] == expectedSha256 &&
              row['bytes'] == expectedBytes &&
              row['etag'] is String &&
              (row['etag'] as String).isNotEmpty) {
            try {
              offset = await _validatedPartialLength(pending, key, id);
              etag = row['etag'] as String;
            } catch (_) {
              await cancelPartial(
                  uid: uid, lessonId: lessonId, sourceVersion: sourceVersion);
            }
          }
        } catch (_) {/* restart if metadata is malformed */}
      }
      if (offset > maxItemBytes) {
        offset = 0;
        etag = null;
      }
      if (offset == 0) {
        await cancelPartial(
            uid: uid, lessonId: lessonId, sourceVersion: sourceVersion);
      }
      http.StreamedResponse response;
      var resumed = false;
      if (offset > 0 && etag != null) {
        final request = http.Request('GET', url)..followRedirects = false;
        request.headers['Range'] = 'bytes=$offset-';
        request.headers['If-Range'] = etag;
        response =
            await _client.send(request).timeout(const Duration(seconds: 30));
        final range = response.headers['content-range'];
        resumed = response.statusCode == 206 &&
            range != null &&
            range.startsWith('bytes $offset-') &&
            response.headers['etag'] == etag;
        if (!resumed && response.statusCode != 200) {
          throw StateError('invalid_resume_response');
        }
      } else {
        final request = http.Request('GET', url)..followRedirects = false;
        response =
            await _client.send(request).timeout(const Duration(seconds: 30));
      }
      if (response.statusCode != 200 && !resumed) {
        throw StateError('download_not_allowed');
      }
      if ((response.contentLength ?? 0) + (resumed ? offset : 0) >
          maxItemBytes) {
        throw StateError('download_too_large');
      }
      if (!resumed) {
        offset = 0;
        await pending.writeAsBytes([]);
      }
      final responseEtag = response.headers['etag'];
      // Weak validators are not safe for byte-range reconstruction.
      if (responseEtag != null &&
          responseEtag.isNotEmpty &&
          !responseEtag.startsWith('W/')) {
        await partialMeta.writeAsString(
            jsonEncode({
              'url': url.toString(),
              'expiresAt': verifiedExpiry.toUtc().toIso8601String(),
              'etag': responseEtag,
              'sha256': expectedSha256,
              'bytes': expectedBytes,
            }),
            flush: true);
      } else if (await partialMeta.exists()) {
        await partialMeta.delete();
      }
      var total = offset;
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 45))) {
        if (_cancelRequested) throw StateError('offline_download_paused');
        if (!verifiedExpiry.isAfter(DateTime.now().toUtc())) {
          throw StateError('offline_lease_expired_during_transfer');
        }
        // Bound frame size, even if the HTTP client emits very large chunks.
        for (var begin = 0; begin < chunk.length; begin += 64 * 1024) {
          if (_cancelRequested) throw StateError('offline_download_paused');
          final end = min(begin + 64 * 1024, chunk.length);
          final part = chunk.sublist(begin, end);
          if (total + part.length > maxItemBytes) {
            throw StateError('download_too_large');
          }
          await _appendEncrypted(pending, key, id, total, part);
          total += part.length;
          progress?.call(
              total,
              response.contentLength == null
                  ? null
                  : response.contentLength! + offset);
        }
      }
      if (_cancelRequested) throw StateError('offline_download_paused');
      if (!verifiedExpiry.isAfter(DateTime.now().toUtc())) {
        throw StateError('offline_lease_expired_during_transfer');
      }
      if (total != expectedBytes) {
        throw StateError('offline_asset_size_mismatch');
      }
      // Encrypt before publishing metadata; incomplete transfers remain private.
      final content = await _decryptPartial(pending, key, id);
      if (digest.sha256.convert(content).toString() != expectedSha256) {
        await cancelPartial(
            uid: uid, lessonId: lessonId, sourceVersion: sourceVersion);
        throw StateError('offline_asset_digest_mismatch');
      }
      final nonce = _cipher.newNonce();
      final box = await _cipher.encrypt(content,
          secretKey: key, nonce: nonce, aad: utf8.encode(id));
      final metadata = jsonEncode({
        'schema': 1,
        'uid': uid,
        'lessonId': lessonId,
        'sourceVersion': sourceVersion,
        'expiresAt': verifiedExpiry.toUtc().toIso8601String(),
        'bytes': total,
        'sha256': expectedSha256,
        'nonce': base64Encode(box.nonce),
        'mac': base64Encode(box.mac.bytes)
      });
      final staged = File('${dir.path}/$id.enc.new');
      await staged.writeAsBytes(box.cipherText, flush: true);
      await staged.rename(encrypted.path);
      final stagedMeta = File('${dir.path}/$id.json.new');
      await stagedMeta.writeAsString(metadata, flush: true);
      await stagedMeta.rename(meta.path);
      finished = true;
      await enforceQuota(uid: uid, protectId: id);
    } finally {
      if (finished) {
        await cancelPartial(
            uid: uid, lessonId: lessonId, sourceVersion: sourceVersion);
      }
      // Network interruptions retain only encrypted authenticated frames.
    }
  }

  Future<bool> available(
      {required String uid,
      required String lessonId,
      required String sourceVersion}) async {
    final dir = await _folder();
    final id = identifier(uid, lessonId, sourceVersion);
    final meta = File('${dir.path}/$id.json');
    final encrypted = File('${dir.path}/$id.enc');
    if (!await meta.exists() || !await encrypted.exists()) return false;
    try {
      final row = jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
      return row['schema'] == 1 &&
          row['uid'] == uid &&
          row['lessonId'] == lessonId &&
          row['sourceVersion'] == sourceVersion &&
          DateTime.parse(row['expiresAt'] as String)
              .isAfter(DateTime.now().toUtc());
    } catch (_) {
      return false;
    }
  }

  /// Decrypts only after checking expiry and AEAD integrity. Returns a temporary
  /// cleartext file for video_player.file; delete it immediately after playback.
  /// OS backups and rooted devices require additional platform hardening.
  Future<File> openTemporary(
      {required String uid,
      required String lessonId,
      required String sourceVersion}) async {
    if (!await available(
        uid: uid, lessonId: lessonId, sourceVersion: sourceVersion)) {
      throw StateError('offline_license_expired_or_missing');
    }
    final dir = await _folder();
    final id = identifier(uid, lessonId, sourceVersion);
    final row = jsonDecode(await File('${dir.path}/$id.json').readAsString())
        as Map<String, dynamic>;
    final encrypted = await File('${dir.path}/$id.enc').readAsBytes();
    final bytes = await _cipher.decrypt(
        SecretBox(encrypted,
            nonce: base64Decode(row['nonce'] as String),
            mac: Mac(base64Decode(row['mac'] as String))),
        secretKey: await _key(uid),
        aad: utf8.encode(id));
    if (row['sha256'] is! String ||
        digest.sha256.convert(bytes).toString() != row['sha256']) {
      throw StateError('offline_asset_digest_mismatch');
    }
    final temporary = await getTemporaryDirectory();
    final file = File('${temporary.path}/lh_$id.mp4');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> delete(
      {required String uid,
      required String lessonId,
      required String sourceVersion}) async {
    final dir = await _folder();
    final id = identifier(uid, lessonId, sourceVersion);
    for (final suffix in [
      'enc',
      'json',
      'pending',
      'partial.json',
      'enc.new',
      'json.new'
    ]) {
      final file = File('${dir.path}/$id.$suffix');
      if (await file.exists()) await file.delete();
    }
    final temp = await getTemporaryDirectory();
    final playback = File('${temp.path}/lh_$id.mp4');
    if (await playback.exists()) await playback.delete();
  }

  Future<int> enforceQuota({required String uid, String? protectId}) async {
    final dir = await _folder();
    final items = <({File file, File meta, int bytes, DateTime modified})>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final row =
            jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
        if (row['uid'] != uid) continue;
        final data =
            File('${entity.path.substring(0, entity.path.length - 5)}.enc');
        if (!await data.exists()) continue;
        final stat = await data.stat();
        items.add((
          file: data,
          meta: entity,
          bytes: stat.size,
          modified: stat.modified
        ));
      } catch (_) {/* malformed metadata is not trusted for eviction */}
    }
    var used = items.fold<int>(0, (sum, item) => sum + item.bytes);
    items.sort((a, b) => a.modified.compareTo(b.modified));
    for (final item in items) {
      if (used <= maxLibraryBytes) break;
      if (protectId != null && item.file.path.endsWith('$protectId.enc')) {
        continue;
      }
      await item.file.delete();
      await item.meta.delete();
      used -= item.bytes;
    }
    if (used > maxLibraryBytes) {
      throw StateError('offline_storage_quota_exceeded');
    }
    return used;
  }

  void close() => _client.close();
}
