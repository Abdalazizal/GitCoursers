import 'bundle_report_contract.dart';

class BundleAuditSide {
  const BundleAuditSide._(this.status, this.bundleDigest, this.fingerprint,
      this.records, this.assets, this.bytes);
  final String status;
  final String? bundleDigest, fingerprint;
  final int? records, assets, bytes;
  factory BundleAuditSide.parse(Object? raw) {
    if (raw is! Map ||
        !const ['verified', 'missing', 'invalid', 'budget']
            .contains(raw['status'])) {
      throw const FormatException('audit side');
    }
    final status = raw['status'] as String;
    if (status != 'verified') {
      if (!BundleReportContract.exact(raw, {'status'})) {
        throw const FormatException('audit side details');
      }
      return BundleAuditSide._(status, null, null, null, null, null);
    }
    if (!BundleReportContract.exact(raw, {
      'status',
      'bundleDigest',
      'fingerprint',
      'records',
      'assets',
      'bytes'
    })) {
      throw const FormatException('audit side fields');
    }
    final records = BundleReportContract.count(raw['records'], 0, 6000),
        assets = BundleReportContract.count(raw['assets'], 0, 1200);
    if (assets > records) throw const FormatException('audit counts');
    return BundleAuditSide._(
        status,
        BundleReportContract.hash(raw['bundleDigest']),
        BundleReportContract.hash(raw['fingerprint']),
        records,
        assets,
        BundleReportContract.count(raw['bytes'], 1, 180 * 1024 * 1024));
  }
}
