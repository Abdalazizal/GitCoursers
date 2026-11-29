import 'dart:convert';
import 'dart:typed_data';

/// Bounded PNG/JPEG offline image attachments. No arbitrary URLs, HTML, SVG,
/// scripts or filesystem paths can be stored or executed in a card.
/// Validates compressed byte size AND pixel dimensions before persistence to
/// mitigate image decoding memory exhaustion. Not a large-file media library.
class StudioCardMedia {
  static const maxBytes = 96 * 1024;
  static const maxCardImages = 1;
  static const maxTotalBytes = 2 * 1024 * 1024;
  static const maxSide = 2048;
  static const maxPixels = 2000000;

  static int _u16(Uint8List bytes, int offset) =>
      (bytes[offset] << 8) | bytes[offset + 1];

  static int _u32(Uint8List bytes, int offset) =>
      (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];

  static bool _dimensions(int w, int h) =>
      w > 0 && h > 0 && w <= maxSide && h <= maxSide && w * h <= maxPixels;

  static String? mime(Uint8List bytes) {
    if (bytes.length < 45 || bytes.length > maxBytes) return null;
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      // IHDR must start immediately after the 8-byte PNG signature.
      if (_u32(bytes, 8) != 13 ||
          bytes[12] != 73 ||
          bytes[13] != 72 ||
          bytes[14] != 68 ||
          bytes[15] != 82) {
        return null;
      }
      if (!_dimensions(_u32(bytes, 16), _u32(bytes, 20))) return null;
      // Require complete, framed PNG chunks including IDAT and the final IEND;
      // otherwise a truncated IHDR-only upload could be saved as an image.
      var offset = 8;
      var hasData = false;
      while (offset + 12 <= bytes.length) {
        final chunkLength = _u32(bytes, offset);
        if (chunkLength < 0 ||
            chunkLength > maxBytes ||
            offset + 12 + chunkLength > bytes.length) {
          return null;
        }
        final start = offset + 4;
        final isData = bytes[start] == 73 &&
            bytes[start + 1] == 68 &&
            bytes[start + 2] == 65 &&
            bytes[start + 3] == 84;
        final isEnd = bytes[start] == 73 &&
            bytes[start + 1] == 69 &&
            bytes[start + 2] == 78 &&
            bytes[start + 3] == 68;
        if (isData) hasData = true;
        offset += 12 + chunkLength;
        if (isEnd) {
          return chunkLength == 0 && hasData && offset == bytes.length
              ? 'image/png'
              : null;
        }
      }
      return null;
    }
    if (bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff &&
        bytes[bytes.length - 2] == 0xff &&
        bytes.last == 0xd9) {
      // JPEG SOF markers provide dimensions without allocating an image.
      var i = 2;
      while (i + 3 < bytes.length) {
        if (bytes[i] != 0xff) return null;
        while (i < bytes.length && bytes[i] == 0xff) {
          i++;
        }
        if (i >= bytes.length) return null;
        final marker = bytes[i++];
        if (marker == 0xd9 || marker == 0xda) break;
        if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
        if (i + 2 > bytes.length) return null;
        final length = _u16(bytes, i);
        if (length < 2 || i + length > bytes.length) return null;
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
          return _dimensions(_u16(bytes, i + 3), _u16(bytes, i + 5))
              ? 'image/jpeg'
              : null;
        }
        i += length;
      }
    }
    return null;
  }

  static String? encode(Uint8List bytes) =>
      mime(bytes) != null ? base64Encode(bytes) : null;

  static Uint8List? decode(Object? text) {
    if (text is! String ||
        text.isEmpty ||
        text.length > ((maxBytes + 2) ~/ 3) * 4 + 4 ||
        !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(text)) {
      return null;
    }
    try {
      final bytes = base64Decode(text);
      return mime(bytes) != null ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  /// Detect total media budget before persistence and after clipboard imports.
  static bool withinBudget(Object? cards) {
    if (cards is! List) return true;
    var total = 0;
    for (final card in cards) {
      if (card is! Map || card['components'] is! List) continue;
      var count = 0;
      for (final component in card['components'] as List) {
        if (component is! Map || component['type'] != 'image') continue;
        final bytes = decode(component['data']);
        if (bytes == null || ++count > maxCardImages) return false;
        total += bytes.length;
        if (total > maxTotalBytes) return false;
      }
    }
    return true;
  }
}
