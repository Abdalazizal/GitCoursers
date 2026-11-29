import 'dart:convert';
import '../../serialization/bounded_json.dart';

/// Shared contract for the local, unsigned operational reports.
abstract final class BundleReportContract {
  static final uuid = RegExp(
      r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$');
  static final hex = RegExp(r'^[a-f0-9]{64}$');
  static Map<String, dynamic> decode(
      List<int> bytes, String institution, String project,
      {required int maxBytes,
      required String scope,
      required Set<String> keys}) {
    if (bytes.isEmpty ||
        bytes.length > maxBytes ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(institution) ||
        RegExp(r'^__.*__$').hasMatch(institution) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project)) {
      throw const FormatException('report scope');
    }
    final raw = BoundedJson.decode(utf8.decode(bytes), maxBytes: maxBytes);
    if (raw is! Map<String, dynamic> ||
        !exact(raw, keys) ||
        raw['scope'] != scope ||
        raw['institutionId'] != institution ||
        raw['sourceProject'] != project ||
        raw['remoteWrites'] != 0 ||
        raw['deleted'] != 0) {
      throw const FormatException('report scope');
    }
    return raw;
  }

  static bool exact(Map data, Set<String> keys) =>
      data.length == keys.length && keys.every(data.containsKey);
  static String hash(Object? v) {
    if (v is! String || !hex.hasMatch(v)) {
      throw const FormatException('report digest');
    }
    return v;
  }

  static String run(Object? v) {
    if (v is! String || !uuid.hasMatch(v)) {
      throw const FormatException('report run');
    }
    return v;
  }

  static int count(Object? v, int min, int max) {
    if (v is! int || v < min || v > max) {
      throw const FormatException('report count');
    }
    return v;
  }

  static DateTime date(Object? v) {
    if (v is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$').hasMatch(v)) {
      throw const FormatException('report clock');
    }
    final d = DateTime.tryParse(v);
    if (d == null || !d.isUtc || d.toIso8601String() != v) {
      throw const FormatException('report clock');
    }
    return d;
  }
}
