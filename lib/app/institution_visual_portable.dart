import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../core/serialization/bounded_json.dart';
import 'institution_visual_profile.dart';

/// A settings-only file, without account identifiers or application data.
abstract final class InstitutionVisualPortable {
  static const maxBytes = 4096, format = 'shca-institution-visual-v1';
  static String _canonical(InstitutionVisualProfile p) =>
      jsonEncode(p.toJson());
  static String _digest(InstitutionVisualProfile p) =>
      sha256.convert(utf8.encode(_canonical(p))).toString();
  static Uint8List encode(InstitutionVisualProfile p) =>
      Uint8List.fromList(utf8.encode(jsonEncode(
          {'format': format, 'profile': p.toJson(), 'sha256': _digest(p)})));
  static InstitutionVisualProfile decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('Visual file limit');
    }
    final raw = BoundedJson.decode(utf8.decode(bytes),
        maxBytes: maxBytes, maxDepth: 5, maxNodes: 30);
    if (raw is! Map ||
        raw.length != 3 ||
        raw['format'] != format ||
        raw['sha256'] is! String) {
      throw const FormatException('Visual file format');
    }
    final p = InstitutionVisualProfile.parse(raw['profile']);
    if (raw['sha256'] != _digest(p)) {
      throw const FormatException('Visual file digest');
    }
    return p;
  }
}
