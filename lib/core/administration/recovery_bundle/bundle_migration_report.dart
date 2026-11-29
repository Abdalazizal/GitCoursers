import 'bundle_report_contract.dart';
import 'bundle_plan_digest.dart';
import 'bundle_migration_counts.dart';
import '../../export/safe_csv.dart';

class BundleMigrationReport {
  const BundleMigrationReport._(
      this.sourceProject,
      this.targetProject,
      this.sourceDigest,
      this.targetDigest,
      this.sourceFingerprint,
      this.targetFingerprint,
      this.records,
      this.media,
      this.sections,
      this.issues,
      this.blocked,
      this.waves,
      this.mediaConsistent,
      this.ready,
      this.digest);
  static const maxBytes = 128 * 1024;
  static const sectionLabels = {
    'catalog': 'الهيكل الأكاديمي',
    'weeks': 'الأسابيع',
    'schedules': 'الجداول',
    'competencies': 'الكفاءات',
    'prerequisites': 'المتطلبات السابقة',
    'unitGates': 'إتاحة الوحدات',
    'assets': 'مرفقات الدروس',
    'quizzes': 'الاختبارات التدريبية',
    'assignments': 'الواجبات',
    'exams': 'الاختبارات الرسمية'
  };
  final String sourceProject,
      targetProject,
      sourceDigest,
      targetDigest,
      sourceFingerprint,
      targetFingerprint,
      digest;
  final BundleMigrationCounts records, media;
  final Map<String, BundleMigrationCounts> sections;
  final int? issues, blocked, waves;
  final bool mediaConsistent, ready;
  factory BundleMigrationReport.parse(
      List<int> bytes, String inst, String source, String target) {
    final r = BundleReportContract.decode(bytes, inst, source,
        maxBytes: maxBytes,
        scope: 'academic_media_bundle_migration_preview_v1',
        keys: {
          'scope',
          'institutionId',
          'sourceProject',
          'targetProject',
          'sourceDigest',
          'targetDigest',
          'sourceFingerprint',
          'targetFingerprint',
          'records',
          'sections',
          'media',
          'dependencies',
          'readyForOfflineReview',
          'productionApproved',
          'remoteWrites',
          'deleted',
          'planDigest'
        });
    if (!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(target) ||
        r['targetProject'] != target ||
        r['productionApproved'] != false) {
      throw const FormatException('Migration scope');
    }
    final rows = BundleMigrationCounts.parse(r['records'], max: 6000),
        media = BundleMigrationCounts.parse(r['media'], max: 1200),
        raw = r['sections'],
        dep = r['dependencies'];
    if (raw is! Map ||
        !BundleReportContract.exact(raw, sectionLabels.keys.toSet()) ||
        dep is! Map ||
        !BundleReportContract.exact(dep, {
          'valid',
          'issues',
          'blocked',
          'waves',
          'mediaConsistent',
          'ready'
        }) ||
        dep['valid'] is! bool ||
        dep['mediaConsistent'] is! bool ||
        dep['ready'] is! bool) {
      throw const FormatException('Migration breakdown');
    }
    final sections = {
      for (final s in sectionLabels.keys)
        s: BundleMigrationCounts.parse(raw[s], max: 1200)
    };
    for (var i = 0; i < 4; i++) {
      if (sections.values.fold<int>(0, (n, x) => n + x.values[i]) !=
          rows.values[i]) {
        throw const FormatException('Migration totals');
      }
    }
    if (media.source > sections['assets']!.source ||
        media.target > sections['assets']!.target) {
      throw const FormatException('Migration assets');
    }
    final valid = dep['valid'] == true;
    if (!valid &&
        (dep['issues'] != null ||
            dep['blocked'] != null ||
            dep['waves'] != null ||
            dep['mediaConsistent'] != false ||
            dep['ready'] != false)) {
      throw const FormatException('Migration dependencies');
    }
    final issues = valid
            ? BundleReportContract.count(dep['issues'], 0, 10000000)
            : null,
        blocked =
            valid ? BundleReportContract.count(dep['blocked'], 0, 6000) : null,
        waves =
            valid ? BundleReportContract.count(dep['waves'], 0, 6000) : null;
    if (dep['ready'] !=
        (valid &&
            issues == 0 &&
            blocked == 0 &&
            dep['mediaConsistent'] == true)) {
      throw const FormatException('Migration dependencies status');
    }
    final ready =
        rows.conflict == 0 && media.conflict == 0 && dep['ready'] == true;
    if (r['readyForOfflineReview'] != ready) {
      throw const FormatException('Migration status');
    }
    return BundleMigrationReport._(
        source,
        target,
        BundleReportContract.hash(r['sourceDigest']),
        BundleReportContract.hash(r['targetDigest']),
        BundleReportContract.hash(r['sourceFingerprint']),
        BundleReportContract.hash(r['targetFingerprint']),
        rows,
        media,
        Map.unmodifiable(sections),
        issues,
        blocked,
        waves,
        dep['mediaConsistent'] == true,
        ready,
        BundlePlanDigest.verify(r));
  }
  String csv() {
    final b = StringBuffer('\uFEFF');
    void line(List<Object?> v) =>
        b.writeln(v.map((x) => SafeCsv.cell(x, singleLine: true)).join(','));
    line(['section', 'add', 'match', 'conflict', 'retain']);
    for (final e in sections.entries) {
      line([e.key, ...e.value.values]);
    }
    line(['all_records', ...records.values]);
    line(['published_media', ...media.values]);
    return b.toString();
  }
}
