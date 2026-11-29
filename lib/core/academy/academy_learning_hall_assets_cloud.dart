/// Strict contract for live authorized lesson files. Signed URLs are transient
/// and MUST NOT be included in the returned listing or persisted locally.
class AcademyLearningHallAssetsCloud {
  const AcademyLearningHallAssetsCloud._();
  static const scope = 'verified_student_lesson_assets';
  static const permitted = <String>{
    'application/pdf',
    'image/png',
    'image/jpeg',
    'text/plain',
    'text/markdown',
    'audio/mpeg',
    'audio/mp4',
    'audio/ogg',
    'audio/wav',
    'video/mp4'
  };
  static bool sha(Object? value) =>
      value is String && RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(value);
  static Map<String, dynamic>? parseList(Object? response) {
    if (response is! Map) return null;
    final data = Map<String, dynamic>.from(response);
    if (data['scope'] != scope ||
        data['items'] is! List ||
        (data['items'] as List).length > 20 ||
        data['hasMore'] is! bool ||
        data['nextCursor'] != null && data['nextCursor'] is! String) {
      return null;
    }
    final rows = (data['items'] as List), ids = <String>{};
    for (final raw in rows) {
      if (raw is! Map ||
          raw['recordId'] is! String ||
          !ids.add(raw['recordId'] as String) ||
          raw['filename'] is! String ||
          raw['filename'].toString().trim().isEmpty ||
          raw['filename'].toString().length > 200 ||
          raw['filename'].toString().contains('/') ||
          raw['filename'].toString().contains('\\') ||
          raw['sizeBytes'] is! int ||
          raw['sizeBytes'] < 1 ||
          raw['sizeBytes'] > 48 * 1024 * 1024 ||
          !sha(raw['sha256']) ||
          raw['mimeType'] is! String ||
          raw['status'] != 'published' ||
          raw.containsKey('url')) {
        return null;
      }
    }
    if (data['hasMore'] == true &&
        (rows.isEmpty ||
            data['nextCursor'] != (rows.last as Map)['recordId'])) {
      return null;
    }
    if (data['hasMore'] == false && data['nextCursor'] != null) return null;
    return data;
  }

  static Uri? downloadUrl(Object? value) {
    if (value is! Map ||
        value['scope'] != 'short_lived_verified_asset_download' ||
        value['expiresInSeconds'] != 60 ||
        value['url'] is! String ||
        value['url'].toString().length > 8192) {
      return null;
    }
    final uri = Uri.tryParse(value['url'] as String);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host != 'storage.googleapis.com' ||
        uri.fragment.isNotEmpty) {
      return null;
    }
    return uri;
  }
}
