/// Versioned, non-URL payload. It contains a bearer secret, never an account ID.
/// The institution is checked before making a verification request.
class AcademyCertificateGrantPayload {
  const AcademyCertificateGrantPayload._();
  static final _institution = RegExp(r'^[A-Za-z0-9_-]{3,80}$');
  static final _token = RegExp(r'^[a-f0-9]{64}$');
  static String encode(String institutionId, String token) {
    if (!_institution.hasMatch(institutionId) || !_token.hasMatch(token)) {
      throw const FormatException('Invalid grant payload');
    }
    return 'SHCA1:$institutionId:$token';
  }

  static String parse(String input, String institutionId) {
    if (!_institution.hasMatch(institutionId)) {
      throw const FormatException('Invalid institution');
    }
    final value = input.trim();
    if (_token.hasMatch(value)) return value;
    final parts = value.split(':');
    if (parts.length != 3 ||
        parts[0] != 'SHCA1' ||
        parts[1] != institutionId ||
        !_token.hasMatch(parts[2])) {
      throw const FormatException('Invalid grant payload');
    }
    return parts[2];
  }
}
