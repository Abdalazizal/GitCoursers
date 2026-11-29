import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'bundle_report_contract.dart';

/// Detects report alteration, not authenticity: anyone with the JSON can recompute it.
abstract final class BundlePlanDigest {
  static String canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return '{${keys.map((k) => '${jsonEncode(k)}:${canonical(value[k])}').join(',')}}';
    }
    if (value is List) return '[${value.map(canonical).join(',')}]';
    if (value == null || value is String || value is bool || value is int) {
      return jsonEncode(value);
    }
    throw const FormatException('Invalid plan value');
  }

  static String verify(Map<String, dynamic> report) {
    final claimed = BundleReportContract.hash(report['planDigest']);
    final payload = Map<String, dynamic>.from(report)..remove('planDigest');
    if (sha256.convert(utf8.encode(canonical(payload))).toString() != claimed) {
      throw const FormatException('Plan digest mismatch');
    }
    return claimed;
  }
}
