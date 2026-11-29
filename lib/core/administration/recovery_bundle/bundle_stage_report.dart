import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';
import 'bundle_migration_report.dart';

/// Local staged-bundle evidence. This report is unsigned; only the CLI can
/// authenticate the encrypted bundle. No remote restoration is implied.
class BundleStageReport {
  const BundleStageReport._(
      this.sourceProject,
      this.targetProject,
      this.migrationDigest,
      this.sourceDigest,
      this.targetDigest,
      this.approval,
      this.mergedFingerprint,
      this.bundleDigest,
      this.records,
      this.assets,
      this.bytes,
      this.digest);
  static const maxBytes = 16384;
  final String sourceProject,
      targetProject,
      migrationDigest,
      sourceDigest,
      targetDigest,
      approval,
      mergedFingerprint,
      bundleDigest,
      digest;
  final int records, assets, bytes;
  factory BundleStageReport.parse(
      List<int> bytes, String inst, String source, String target) {
    final r = BundleReportContract.decode(bytes, inst, source,
        maxBytes: maxBytes,
        scope: 'academic_media_bundle_staged_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'targetProject',
          'migrationDigest',
          'sourceDigest',
          'targetDigest',
          'approval',
          'mergedFingerprint',
          'bundleDigest',
          'records',
          'assets',
          'bytes',
          'productionApproved',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    if (!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(target) ||
        r['targetProject'] != target ||
        r['productionApproved'] != false) {
      throw const FormatException('Stage scope');
    }
    if (BundleReportContract.count(r['assets'], 0, 1200) >
        BundleReportContract.count(r['records'], 0, 6000)) {
      throw const FormatException('Stage count');
    }
    return BundleStageReport._(
        source,
        target,
        BundleReportContract.hash(r['migrationDigest']),
        BundleReportContract.hash(r['sourceDigest']),
        BundleReportContract.hash(r['targetDigest']),
        BundleReportContract.hash(r['approval']),
        BundleReportContract.hash(r['mergedFingerprint']),
        BundleReportContract.hash(r['bundleDigest']),
        BundleReportContract.count(r['records'], 0, 6000),
        BundleReportContract.count(r['assets'], 0, 1200),
        BundleReportContract.count(r['bytes'], 1, 180 * 1024 * 1024),
        BundlePlanDigest.verify(r));
  }
  bool matches(BundleMigrationReport plan) =>
      plan.ready &&
      sourceProject == plan.sourceProject &&
      targetProject == plan.targetProject &&
      migrationDigest == plan.digest &&
      sourceDigest == plan.sourceDigest &&
      targetDigest == plan.targetDigest &&
      records == plan.records.add + plan.records.match + plan.records.retain &&
      assets == plan.media.add + plan.media.match + plan.media.retain;
}
