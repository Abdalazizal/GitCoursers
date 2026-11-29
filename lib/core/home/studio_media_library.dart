import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import '../storage/local_store.dart';

/// Offline library of bounded binary attachments, distinct from embedded card
/// thumbnails. MIME determined by signature, never by user filename/extension.
/// Storage uses Hive's existing local store; large video streaming is NOT yet
/// implemented. No remote URLs, SVG, scripts or executable attachment types.
class StudioMediaLibrary {
  StudioMediaLibrary(this.store);
  final LocalStore store;
  static const storageKey = 'studio_media_library_v1';
  static const maxCount = 12;
  static const maxFileBytes = 1024 * 1024;
  static const maxTotalBytes = 6 * 1024 * 1024;

  static String? mime(Uint8List bytes) {
    if (bytes.length < 12 || bytes.length > maxFileBytes) return null;
    bool begins(List<int> expected, [int offset = 0]) =>
        bytes.length >= offset + expected.length &&
        List.generate(expected.length, (i) => bytes[offset + i] == expected[i])
            .every((value) => value);
    int u16(int off) => (bytes[off] << 8) | bytes[off + 1];
    int u32(int off) =>
        (bytes[off] << 24) |
        (bytes[off + 1] << 16) |
        (bytes[off + 2] << 8) |
        bytes[off + 3];
    bool sized(int w, int h) =>
        w > 0 && h > 0 && w <= 4096 && h <= 4096 && w * h <= 8000000;
    if (begins([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      if (bytes.length < 45 ||
          u32(8) != 13 ||
          !begins([73, 72, 68, 82], 12) ||
          !sized(u32(16), u32(20))) {
        return null;
      }
      var pos = 8;
      var hasData = false;
      while (pos + 12 <= bytes.length) {
        final length = u32(pos);
        if (length < 0 ||
            length > maxFileBytes ||
            pos + 12 + length > bytes.length) {
          return null;
        }
        if (begins([73, 68, 65, 84], pos + 4)) hasData = true;
        final finish = begins([73, 69, 78, 68], pos + 4);
        pos += 12 + length;
        if (finish) {
          return length == 0 && hasData && pos == bytes.length
              ? 'image/png'
              : null;
        }
      }
      return null;
    }
    if (begins([0xff, 0xd8, 0xff]) &&
        bytes[bytes.length - 2] == 0xff &&
        bytes.last == 0xd9) {
      var pos = 2;
      while (pos + 4 < bytes.length) {
        if (bytes[pos] != 0xff) return null;
        while (pos < bytes.length && bytes[pos] == 0xff) {
          pos++;
        }
        if (pos >= bytes.length) return null;
        final marker = bytes[pos++];
        if (marker == 0xd9 || marker == 0xda) break;
        if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
        if (pos + 2 > bytes.length) return null;
        final length = u16(pos);
        if (length < 2 || pos + length > bytes.length) return null;
        if (const [
          0xc0,
          0xc1,
          0xc2,
          0xc3,
          0xc5,
          0xc6,
          0xc7,
          0xc9,
          0xca,
          0xcb,
          0xcd,
          0xce,
          0xcf
        ].contains(marker)) {
          if (length < 7) return null;
          return sized(u16(pos + 3), u16(pos + 5)) ? 'image/jpeg' : null;
        }
        pos += length;
      }
      return null;
    }
    if (begins([0x25, 0x50, 0x44, 0x46, 0x2d]) &&
        utf8
            .decode(
                bytes.sublist(bytes.length > 1024 ? bytes.length - 1024 : 0),
                allowMalformed: true)
            .contains('%%EOF')) {
      return 'application/pdf';
    }
    if (begins([73, 68, 51]) ||
        (bytes[0] == 0xff && (bytes[1] & 0xe0) == 0xe0)) {
      return 'audio/mpeg';
    }
    if (begins([82, 73, 70, 70]) &&
        begins([87, 65, 86, 69], 8) &&
        bytes.length >= 44 &&
        ((bytes[4]) | (bytes[5] << 8) | (bytes[6] << 16) | (bytes[7] << 24)) ==
            bytes.length - 8 &&
        begins([102, 109, 116, 32], 12)) {
      return 'audio/wav';
    }
    // Reject arbitrary files with 'ftyp' at offset 4. Require an MP4
    // compatible brand and a bounded, correctly sized first box.
    if (begins([102, 116, 121, 112], 4) && bytes.length >= 24) {
      final boxSize = u32(0);
      final brand = ascii.decode(bytes.sublist(8, 12), allowInvalid: true);
      if (boxSize >= 16 &&
          boxSize <= bytes.length &&
          const ['isom', 'iso2', 'mp41', 'mp42', 'avc1', 'M4V ']
              .contains(brand)) {
        return 'video/mp4';
      }
    }
    return null;
  }

  static String _safeName(String name) =>
      name.replaceAll(RegExp(r'[/\\\x00-\x1f]'), '_').trim();

  List<Map<String, dynamic>> listing() {
    final records = store.readRecords(storageKey);
    if (records.length > maxCount) {
      throw const FormatException('مكتبة وسائط غير صالحة.');
    }
    return records;
  }

  static int _total(List<Map<String, dynamic>> records) => records.fold<int>(
      0, (sum, e) => sum + (e['size'] is int ? e['size'] as int : 0));

  Future<Map<String, dynamic>> add(String name, Uint8List bytes) async {
    final detected = mime(bytes);
    final label = _safeName(name);
    if (detected == null || label.isEmpty || label.length > 100) {
      throw const FormatException('الملف غير معتمد أو حجمه يتجاوز 1 ميجابايت.');
    }
    final raw = store.read(storageKey);
    final previous = listing();
    if (previous.length >= maxCount ||
        _total(previous) + bytes.length > maxTotalBytes) {
      throw const FormatException('وصلت المكتبة إلى حد التخزين المحلي.');
    }
    final hash = await Sha256().hash(bytes);
    final fingerprint =
        hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (previous.any((e) => e['sha256'] == fingerprint)) {
      throw const FormatException(
          'الملف موجود بالفعل؛ لا حاجة لتخزين نسخة ثانية.');
    }
    final entry = <String, dynamic>{
      'id': 'media_${DateTime.now().microsecondsSinceEpoch}',
      'name': label,
      'mime': detected,
      'size': bytes.length,
      'sha256': fingerprint,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'content': base64Encode(bytes)
    };
    await store.writeRecordsBatch({
      storageKey: [...previous, entry]
    }, expectedRaw: {
      storageKey: raw
    });
    return entry;
  }

  Future<Uint8List> readVerified(String id) async {
    final matches = listing().where((r) => r['id'] == id).toList();
    if (matches.length != 1 || matches.single['content'] is! String) {
      throw const FormatException('المرفق غير متوفر.');
    }
    final row = matches.single;
    final data = base64Decode(row['content'] as String);
    final bytes = Uint8List.fromList(data);
    final hash = await Sha256().hash(bytes);
    final fingerprint =
        hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (mime(bytes) != row['mime'] ||
        row['size'] != bytes.length ||
        fingerprint != row['sha256']) {
      throw const FormatException('تلف محتوى المرفق أو اختلاف بصمته.');
    }
    return bytes;
  }

  Future<void> remove(String id) async {
    final raw = store.read(storageKey);
    final previous = listing();
    if (!previous.any((e) => e['id'] == id)) {
      throw const FormatException('المرفق غير موجود.');
    }
    await store.writeRecordsBatch(
        {storageKey: previous.where((e) => e['id'] != id).toList()},
        expectedRaw: {storageKey: raw});
  }
}
