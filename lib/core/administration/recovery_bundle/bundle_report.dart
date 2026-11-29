import 'dart:convert';
import 'dart:typed_data';

/// An offline receipt summary, not a live attestation of the archive.
class RecoveryBundleReport {
  const RecoveryBundleReport._(
      this.institutionId,
      this.sourceProject,
      this.fingerprint,
      this.bundleDigest,
      this.records,
      this.assets,
      this.files,
      this.bytes,
      this.checkedAt);
  final String institutionId, sourceProject, fingerprint, bundleDigest;
  final int records, assets, files, bytes;
  final DateTime checkedAt;
  static const maxBytes = 16384;
  static RecoveryBundleReport parse(
      Uint8List raw, String institution, String project) {
    if (raw.isEmpty || raw.length > maxBytes) {
      throw const FormatException('report size');
    }
    final r = jsonDecode(utf8.decode(raw));
    const keys = {
      'scope',
      'institutionId',
      'sourceProject',
      'fingerprint',
      'records',
      'assets',
      'files',
      'bytes',
      'bundleDigest',
      'remoteWrites',
      'checkedAt'
    };
    if (r is! Map<String, dynamic> ||
        r.length != keys.length ||
        !keys.every(r.containsKey) ||
        r['scope'] != 'academic_media_bundle_verified_v1' ||
        r['institutionId'] != institution ||
        r['sourceProject'] != project ||
        r['remoteWrites'] != 0 ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(institution) ||
        RegExp(r'^__.*__$').hasMatch(institution) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project)) {
      throw const FormatException('report scope');
    }
    String hash(String key) {
      final v = r[key];
      if (v is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(v)) {
        throw const FormatException('report fingerprint');
      }
      return v;
    }

    int count(String key, int min, int max) {
      final v = r[key];
      if (v is! int || v < min || v > max) {
        throw const FormatException('report count');
      }
      return v;
    }

    final records = count('records', 0, 6000),
        assets = count('assets', 0, 1200),
        files = count('files', 3, 1203),
        bytes = count('bytes', 1, 180 * 1024 * 1024);
    if (files != assets + 3 || assets > records) {
      throw const FormatException('report counts');
    }
    final value = r['checkedAt'];
    final checked = value is String ? DateTime.tryParse(value) : null;
    if (checked == null ||
        !checked.isUtc ||
        checked.toIso8601String() != value) {
      throw const FormatException('report date');
    }
    return RecoveryBundleReport._(institution, project, hash('fingerprint'),
        hash('bundleDigest'), records, assets, files, bytes, checked);
  }
}
