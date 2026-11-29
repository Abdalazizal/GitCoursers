import 'dart:convert';
import 'academy_certificate_grant_payload.dart';

/// A private bearer packet. Signature verification and revocation checking are
/// always performed by the authenticated server, not by this parser.
class AcademySignedCertificatePayload {
  const AcademySignedCertificatePayload._();
  static const prefix = 'SHCAS1:';
  static String encode(
      String institutionId, String token, Map<dynamic, dynamic> signed) {
    AcademyCertificateGrantPayload.encode(institutionId, token);
    final result = <String, dynamic>{
      'institutionId': institutionId,
      'token': token,
      'payload': signed['payload'],
      'signature': signed['signature']
    };
    final text = '$prefix${jsonEncode(result)}';
    parse(text, institutionId);
    return text;
  }

  static Map<String, dynamic> parse(String text, String institutionId) {
    final value = text.trim();
    if (!value.startsWith(prefix) || value.length > 5000) {
      throw const FormatException('Invalid signed packet');
    }
    final decoded = jsonDecode(value.substring(prefix.length));
    if (decoded is! Map ||
        decoded.length != 4 ||
        decoded['institutionId'] != institutionId ||
        decoded['token'] is! String ||
        decoded['payload'] is! Map ||
        decoded['signature'] is! String) {
      throw const FormatException('Invalid signed packet');
    }
    AcademyCertificateGrantPayload.encode(
        institutionId, decoded['token'] as String);
    final p = decoded['payload'] as Map;
    if (p['institutionId'] != institutionId ||
        p['version'] != 1 ||
        !RegExp(r'^[A-Za-z0-9_-]{86}$')
            .hasMatch(decoded['signature'] as String)) {
      throw const FormatException('Invalid signature');
    }
    return Map<String, dynamic>.from(decoded);
  }
}
