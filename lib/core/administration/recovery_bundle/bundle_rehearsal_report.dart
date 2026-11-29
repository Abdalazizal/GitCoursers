import 'dart:convert';
import '../../serialization/bounded_json.dart';
import 'bundle_report_contract.dart';

class BundleRehearsalReport {
  BundleRehearsalReport._(Map<String, dynamic> value)
      : data = Map.unmodifiable(value);
  final Map<String, dynamic> data;
  static const maxBytes = 65536;
  static const common = {
    'scope',
    'institutionId',
    'sourceProject',
    'targetProject',
    'bundleDigest',
    'fingerprint',
    'approval',
    'records',
    'assets',
    'plaintextLocalMedia',
    'productionWrites'
  };
  bool get preview =>
      data['scope'] == 'academic_media_bundle_rehearsal_preview_v1';
  bool get verified => !preview && data['matches'] == true;
  static BundleRehearsalReport parse(
      List<int> bytes, String inst, String source, String target) {
    final v = BoundedJson.decode(utf8.decode(bytes),
        maxBytes: maxBytes, maxDepth: 3, maxNodes: 100);
    if (v is! Map<String, dynamic> ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(inst) ||
        RegExp(r'^__.*__$').hasMatch(inst) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(source) ||
        !RegExp(r'^demo-shca-[a-z0-9-]+[a-z0-9]$').hasMatch(target) ||
        target.length > 30 ||
        source == target ||
        v['institutionId'] != inst ||
        v['sourceProject'] != source ||
        v['targetProject'] != target ||
        v['plaintextLocalMedia'] != true ||
        v['productionWrites'] != 0) {
      throw const FormatException('rehearsal scope');
    }
    for (final key in ['bundleDigest', 'fingerprint', 'approval']) {
      BundleReportContract.hash(v[key]);
    }
    final records = BundleReportContract.count(v['records'], 0, 6000),
        assets = BundleReportContract.count(v['assets'], 0, 1200);
    if (v['scope'] == 'academic_media_bundle_rehearsal_preview_v1') {
      if (!BundleReportContract.exact(v, {
            ...common,
            'batches',
            'issues',
            'blocked',
            'invalidValues',
            'ready'
          }) ||
          v['ready'] is! bool) {
        throw const FormatException('rehearsal preview');
      }
      BundleReportContract.count(v['batches'], 0, 6000);
      for (final key in ['issues', 'blocked', 'invalidValues']) {
        BundleReportContract.count(v[key], 0, 1000000);
      }
      if (v['ready'] == true &&
          (v['issues'] != 0 || v['blocked'] != 0 || v['invalidValues'] != 0)) {
        throw const FormatException('rehearsal readiness');
      }
    } else if (v['scope'] == 'academic_media_bundle_rehearsal_result_v1') {
      if (!BundleReportContract.exact(v, {
            ...common,
            'verifiedRecords',
            'completedBatches',
            'totalBatches',
            'verifiedAssets',
            'mediaStatus',
            'databaseStatus',
            'matches'
          }) ||
          v['matches'] is! bool) {
        throw const FormatException('rehearsal result');
      }
      final total = BundleReportContract.count(v['totalBatches'], 0, 6000),
          completed =
              BundleReportContract.count(v['completedBatches'], 0, total),
          vr = BundleReportContract.count(v['verifiedRecords'], 0, records),
          va = BundleReportContract.count(v['verifiedAssets'], 0, assets);
      if (!['absent', 'in_progress', 'verified'].contains(v['mediaStatus']) ||
          !['absent', 'in_progress', 'verified']
              .contains(v['databaseStatus'])) {
        throw const FormatException('rehearsal status');
      }
      final matches = v['mediaStatus'] == 'verified' &&
          v['databaseStatus'] == 'verified' &&
          vr == records &&
          va == assets &&
          completed == total;
      if (v['matches'] != matches ||
          (v['mediaStatus'] == 'verified' && va != assets) ||
          (v['databaseStatus'] == 'verified' &&
              (vr != records || completed != total))) {
        throw const FormatException('rehearsal consistency');
      }
    } else {
      throw const FormatException('rehearsal format');
    }
    return BundleRehearsalReport._(v);
  }

  bool matchesPlan(BundleRehearsalReport plan) =>
      !preview &&
      plan.preview &&
      plan.data['ready'] == true &&
      [
        'institutionId',
        'sourceProject',
        'targetProject',
        'bundleDigest',
        'fingerprint',
        'approval',
        'records',
        'assets'
      ].every((key) => data[key] == plan.data[key]) &&
      data['totalBatches'] == plan.data['batches'];
}
