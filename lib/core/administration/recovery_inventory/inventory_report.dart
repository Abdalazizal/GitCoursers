import 'dart:convert';
import 'inventory_entry.dart';
import 'inventory_coverage.dart';
import 'inventory_budget.dart';

class RecoveryInventoryReport {
  const RecoveryInventoryReport(
      {required this.institutionId,
      required this.sourceProject,
      required this.hold,
      required this.keep,
      required this.days,
      required this.ignored,
      required this.entries,
      this.coverage,
      this.budget});
  static const maxBytes = 1024 * 1024;
  final String institutionId, sourceProject;
  final bool hold;
  final int keep, days, ignored;
  final List<RecoveryInventoryEntry> entries;
  final RecoveryInventoryCoverage? coverage;
  final RecoveryInventoryBudget? budget;
  int get verified => entries.where((e) => e.verified).length;
  int get unverified => entries.length - verified;
  int get candidates =>
      entries.where((e) => e.decision == 'review_candidate').length;
  factory RecoveryInventoryReport.parse(
      List<int> bytes, String expectedInstitution) {
    if (bytes.length > maxBytes) {
      throw const FormatException('report too large');
    }
    final raw = jsonDecode(utf8.decode(bytes));
    if (raw is! Map<String, dynamic> ||
        raw['scope'] != 'academic_archive_inventory_read_only' ||
        raw['institutionId'] != expectedInstitution ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(expectedInstitution) ||
        RegExp(r'^__.*__$').hasMatch(expectedInstitution) ||
        raw['deleted'] != 0 ||
        raw['dateBasis'] != 'unauthenticated_filename_utc_day') {
      throw const FormatException('invalid scope');
    }
    final project = raw['sourceProject'],
        hold = raw['hold'],
        policy = raw['policy'],
        items = raw['entries'],
        ignored = raw['ignoredCount'];
    if (project is! String ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project) ||
        hold is! bool ||
        policy is! Map ||
        items is! List ||
        items.length > 500 ||
        ignored is! int ||
        ignored < 0 ||
        ignored + items.length > 500) {
      throw const FormatException('invalid report');
    }
    final keep = policy['keep'], days = policy['days'];
    if (keep is! int ||
        keep < 2 ||
        keep > 100 ||
        days is! int ||
        days < 1 ||
        days > 3650) {
      throw const FormatException('invalid policy');
    }
    final entries = items
        .map((e) => RecoveryInventoryEntry.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
    if (entries.map((e) => e.name).toSet().length != entries.length) {
      throw const FormatException('duplicate name');
    }
    final r = RecoveryInventoryReport(
        institutionId: expectedInstitution,
        sourceProject: project,
        hold: hold,
        keep: keep,
        days: days,
        ignored: ignored,
        entries: List.unmodifiable(entries),
        budget: raw['budget'] == null
            ? null
            : RecoveryInventoryBudget.parse(raw['budget']),
        coverage: raw['coverage'] == null
            ? null
            : RecoveryInventoryCoverage.parse(raw['coverage'] as Map));
    if (raw['verified'] != r.verified ||
        raw['unverified'] != r.unverified ||
        raw['reviewCandidates'] != r.candidates ||
        (hold && r.candidates != 0) ||
        (!hold && r.unverified != 0)) {
      throw const FormatException('inconsistent counts');
    }
    if (r.coverage != null && r.coverage!.verifiedDays > r.verified) {
      throw const FormatException('inconsistent coverage');
    }
    final skipped = entries.where((e) => e.status == 'budget_exceeded').length;
    if ((r.budget == null && skipped != 0) ||
        (r.budget != null &&
            (r.budget!.skipped != skipped ||
                r.budget!.attempted < r.verified ||
                r.budget!.attempted + skipped > entries.length))) {
      throw const FormatException('inconsistent budget');
    }
    return r;
  }
}
