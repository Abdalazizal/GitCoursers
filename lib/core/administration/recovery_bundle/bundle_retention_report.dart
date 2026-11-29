import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';
import '../../export/safe_csv.dart';

class BundleRetentionRow {
  const BundleRetentionRow(this.runId, this.fingerprint, this.bundleDigest,
      this.finished, this.bytes, this.decision);
  final String runId, fingerprint, bundleDigest, decision;
  final DateTime finished;
  final int bytes;
  static const labels = {
    'hold': 'إيقاف المراجعة',
    'keep_latest': 'ضمن أحدث النسخ',
    'keep_distinct': 'حماية تنوع المحتوى',
    'keep_recent': 'ضمن مدة الاحتفاظ',
    'review_candidate': 'مرشح للمراجعة اليدوية'
  };
  factory BundleRetentionRow.parse(Object? raw) {
    if (raw is! Map ||
        !BundleReportContract.exact(raw, {
          'runId',
          'fingerprint',
          'bundleDigest',
          'finishedAt',
          'bytes',
          'decision'
        }) ||
        !labels.containsKey(raw['decision'])) {
      throw const FormatException('Retention row');
    }
    return BundleRetentionRow(
        BundleReportContract.run(raw['runId']),
        BundleReportContract.hash(raw['fingerprint']),
        BundleReportContract.hash(raw['bundleDigest']),
        BundleReportContract.date(raw['finishedAt']),
        BundleReportContract.count(raw['bytes'], 1, 180 * 1024 * 1024),
        raw['decision'] as String);
  }
}

class BundleRetentionReport {
  const BundleRetentionReport._(
      this.checked,
      this.minDistinct,
      this.minRuns,
      this.minDays,
      this.catalog,
      this.matched,
      this.unmatched,
      this.invalidReports,
      this.distinct,
      this.reasons,
      this.rows,
      this.candidates,
      this.hold,
      this.digest);
  static const maxBytes = 128 * 1024;
  static const reasonLabels = {
    'empty': 'لا توجد دورات',
    'catalog_limit': 'تجاوز حد الجرد الشامل',
    'invalid_reports': 'تقارير غير صالحة',
    'unmatched_evidence': 'فجوات في الأدلة أو النسخ',
    'catalog_changed': 'تغير الجرد أثناء الفحص',
    'minimum_or_clock': 'تنوع أو عدد غير كافٍ، أو تاريخ مستقبلي'
  };
  final DateTime checked;
  final int minDistinct,
      minRuns,
      minDays,
      catalog,
      matched,
      unmatched,
      invalidReports,
      distinct,
      candidates;
  final List<String> reasons;
  final List<BundleRetentionRow> rows;
  final bool hold;
  final String digest;
  factory BundleRetentionReport.parse(
      List<int> bytes, String inst, String source) {
    final r = BundleReportContract.decode(bytes, inst, source,
        maxBytes: maxBytes,
        scope: 'academic_media_bundle_retention_preview_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'checkedAt',
          'policy',
          'catalogRuns',
          'matched',
          'unmatched',
          'invalidReports',
          'distinct',
          'reasons',
          'rows',
          'reviewCandidates',
          'hold',
          'datesAuthenticated',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    final p = r['policy'], raw = r['rows'], why = r['reasons'];
    if (p is! Map ||
        !BundleReportContract.exact(p, {'minDistinct', 'minRuns', 'minDays'}) ||
        raw is! List ||
        raw.length > 20 ||
        why is! List ||
        why.any((x) => !reasonLabels.containsKey(x)) ||
        why.toSet().length != why.length ||
        r['datesAuthenticated'] != false) {
      throw const FormatException('Retention contract');
    }
    final minDistinct = BundleReportContract.count(p['minDistinct'], 2, 20),
        minRuns = BundleReportContract.count(p['minRuns'], minDistinct, 20),
        minDays = BundleReportContract.count(p['minDays'], 1, 3650),
        catalog = BundleReportContract.count(r['catalogRuns'], 0, 1000),
        matched = BundleReportContract.count(r['matched'], 0, 20),
        unmatched = BundleReportContract.count(r['unmatched'], 0, 20),
        invalid = BundleReportContract.count(r['invalidReports'], 0, 1000),
        distinct = BundleReportContract.count(r['distinct'], 0, 20),
        candidates = BundleReportContract.count(r['reviewCandidates'], 0, 20),
        checked = BundleReportContract.date(r['checkedAt']);
    final rows = raw.map(BundleRetentionRow.parse).toList(),
        hold = why.isNotEmpty;
    if (r['hold'] != hold ||
        rows.length != matched ||
        rows.map((x) => x.runId).toSet().length != matched ||
        rows.map((x) => x.fingerprint).toSet().length != distinct ||
        rows.where((x) => x.decision == 'review_candidate').length !=
            candidates ||
        ((catalog == 0 || catalog > 20)
            ? (matched != 0 || unmatched != 0 || !hold)
            : matched + unmatched != catalog)) {
      throw const FormatException('Retention totals');
    }
    if (!hold &&
        (invalid != 0 ||
            unmatched != 0 ||
            distinct < minDistinct ||
            matched < minRuns ||
            rows.any((x) => x.finished.isAfter(checked)))) {
      throw const FormatException('Retention safeguards');
    }
    final seen = <String>{};
    for (var i = 0; i < rows.length; i++) {
      final x = rows[i];
      if (i > 0 &&
          (x.finished.isAfter(rows[i - 1].finished) ||
              (x.finished == rows[i - 1].finished &&
                  x.runId.compareTo(rows[i - 1].runId) < 0))) {
        throw const FormatException('Retention ordering');
      }
      final protect = seen.length < minDistinct && seen.add(x.fingerprint);
      final decision = hold
          ? 'hold'
          : i < minRuns
              ? 'keep_latest'
              : protect
                  ? 'keep_distinct'
                  : checked.difference(x.finished).inMilliseconds <
                          minDays * 86400000
                      ? 'keep_recent'
                      : 'review_candidate';
      if (x.decision != decision) {
        throw const FormatException('Retention decision');
      }
    }
    return BundleRetentionReport._(
        checked,
        minDistinct,
        minRuns,
        minDays,
        catalog,
        matched,
        unmatched,
        invalid,
        distinct,
        List<String>.unmodifiable(why),
        List.unmodifiable(rows),
        candidates,
        hold,
        BundlePlanDigest.verify(r));
  }
  List<BundleRetentionRow> filter(String decision, String query) => rows
      .where((x) =>
          (decision == 'all' || x.decision == decision) &&
          (x.runId.contains(query.trim().toLowerCase()) ||
              x.fingerprint.contains(query.trim().toLowerCase())))
      .toList();
  static String csv(List<BundleRetentionRow> rows) {
    final out = StringBuffer('\uFEFF');
    void line(List<Object?> v) =>
        out.writeln(v.map((x) => SafeCsv.cell(x, singleLine: true)).join(','));
    line([
      'run_id',
      'fingerprint',
      'bundle_digest',
      'reported_finished_utc',
      'bytes',
      'decision'
    ]);
    for (final r in rows) {
      line([
        r.runId,
        r.fingerprint,
        r.bundleDigest,
        r.finished.toIso8601String(),
        r.bytes,
        r.decision
      ]);
    }
    return out.toString();
  }
}
