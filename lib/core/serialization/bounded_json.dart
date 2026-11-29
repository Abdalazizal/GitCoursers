import 'dart:convert';

/// Reject deeply nested JSON before decoding; quotes and escaped backslashes
/// are recognized so Markdown code inside a string is not counted as structure.
abstract final class BoundedJson {
  static Object? decode(String raw,
      {int maxBytes = 500000, int maxDepth = 24, int maxNodes = 120000}) {
    if (utf8.encode(raw).length > maxBytes) {
      throw const FormatException('JSON size');
    }
    var depth = 0;
    bool quoted = false, escaped = false;
    for (final c in raw.codeUnits) {
      if (quoted) {
        if (escaped) {
          escaped = false;
        } else if (c == 92) {
          escaped = true;
        } else if (c == 34) {
          quoted = false;
        }
        continue;
      }
      if (c == 34) {
        quoted = true;
      } else if (c == 123 || c == 91) {
        if (++depth > maxDepth) throw const FormatException('JSON depth');
      } else if (c == 125 || c == 93) {
        if (--depth < 0) throw const FormatException('JSON structure');
      }
    }
    if (depth != 0 || quoted) throw const FormatException('JSON structure');
    final value = jsonDecode(raw), stack = <Object?>[value];
    var nodes = 0;
    while (stack.isNotEmpty) {
      final item = stack.removeLast();
      if (++nodes > maxNodes) throw const FormatException('JSON nodes');
      if (item is List) {
        if (nodes + stack.length + item.length > maxNodes) {
          throw const FormatException('JSON nodes');
        }
        stack.addAll(item);
      } else if (item is Map) {
        if (item.length > 128 ||
            nodes + stack.length + item.length > maxNodes ||
            item.keys.any(
                (k) => k is! String || k.length > 160 || k == '__proto__')) {
          throw const FormatException('JSON keys');
        }
        stack.addAll(item.values);
      } else if (item is num &&
          (!item.isFinite ||
              (item is int &&
                  (item > 9007199254740991 || item < -9007199254740991)))) {
        throw const FormatException('JSON number');
      }
    }
    return value;
  }
}
