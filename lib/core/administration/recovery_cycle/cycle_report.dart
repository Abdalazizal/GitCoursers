import 'dart:convert';
import '../recovery_replica/replica_entry.dart';
import 'cycle_archive.dart';
import 'cycle_inventory.dart';
import 'cycle_coverage.dart';

class RecoveryCycleReport {
  const RecoveryCycleReport(
      {required this.runId,
      required this.approval,
      required this.started,
      required this.finished,
      required this.status,
      required this.stage,
      this.archive,
      this.replica,
      this.primary,
      this.secondary,
      this.coverage});
  static const maxBytes = 65536;
  final String runId, approval, status, stage;
  final DateTime started, finished;
  final CycleArchive? archive;
  final CycleReplica? replica;
  final CycleInventory? primary, secondary;
  final CycleCoverage? coverage;
  static const stages = [
    'snapshot',
    'primary',
    'replica',
    'inventory',
    'complete'
  ];
  factory RecoveryCycleReport.parse(
      List<int> bytes, String institution, String source) {
    if (bytes.length > maxBytes ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(institution) ||
        RegExp(r'^__.*__$').hasMatch(institution) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(source)) {
      throw const FormatException('invalid report scope');
    }
    final d = jsonDecode(utf8.decode(bytes));
    const keys = [
      'scope',
      'institutionId',
      'sourceProject',
      'runId',
      'approval',
      'startedAt',
      'finishedAt',
      'status',
      'stage',
      'archive',
      'replica',
      'primaryInventory',
      'replicaInventory',
      'coverage',
      'deleted'
    ];
    if (d is! Map ||
        d.length != keys.length ||
        !keys.every(d.containsKey) ||
        d['scope'] != 'academic_recovery_cycle_v1' ||
        d['institutionId'] != institution ||
        d['sourceProject'] != source ||
        d['deleted'] != 0 ||
        d['runId'] is! String ||
        !RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$')
            .hasMatch(d['runId'] as String) ||
        d['approval'] is! String ||
        !ReplicaEntry.hex.hasMatch(d['approval'] as String) ||
        !const ['failed', 'verified', 'review_required']
            .contains(d['status']) ||
        !stages.contains(d['stage'])) {
      throw const FormatException('invalid cycle report');
    }
    DateTime date(String key) {
      final v = d[key];
      if (v is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$')
              .hasMatch(v)) {
        throw const FormatException('invalid clock');
      }
      final parsed = DateTime.tryParse(v);
      if (parsed == null || parsed.toIso8601String() != v) {
        throw const FormatException('invalid clock');
      }
      return parsed;
    }

    final started = date('startedAt'),
        finished = date('finishedAt'),
        status = d['status'] as String,
        stage = d['stage'] as String;
    final a = d['archive'] == null ? null : CycleArchive.parse(d['archive']),
        r = d['replica'] == null ? null : CycleReplica.parse(d['replica']),
        p = d['primaryInventory'] == null
            ? null
            : CycleInventory.parse(d['primaryInventory']),
        s = d['replicaInventory'] == null
            ? null
            : CycleInventory.parse(d['replicaInventory']);
    final index = stages.indexOf(stage);
    final coverage = d['coverage'] == null
        ? null
        : (p == null || s == null
            ? throw const FormatException('missing inventory')
            : CycleCoverage.parse(d['coverage'], p, s));
    if (finished.isBefore(started) ||
        (status == 'failed') == (stage == 'complete') ||
        (a != null) != (index >= 2) ||
        (r != null) != (index >= 3) ||
        (p != null && index < 3) ||
        (s != null && (p == null || index != 4)) ||
        (index == 4 && (p == null || s == null || coverage == null)) ||
        (index != 4 && coverage != null) ||
        (index == 4 &&
            ((status == 'review_required') !=
                (p!.hold || s!.hold || coverage!.requiresReview)))) {
      throw const FormatException('inconsistent cycle stages');
    }
    return RecoveryCycleReport(
        runId: d['runId'] as String,
        approval: d['approval'] as String,
        started: started,
        finished: finished,
        status: status,
        stage: stage,
        archive: a,
        replica: r,
        primary: p,
        secondary: s,
        coverage: coverage);
  }
}
