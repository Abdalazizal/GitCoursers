import 'dart:convert';
import 'replica_entry.dart';

class ReplicaReport {
  const ReplicaReport(
      this.institution, this.project, this.approval, this.entries);
  static const maxBytes = 128 * 1024;
  final String institution, project, approval;
  final List<ReplicaEntry> entries;
  int get identical => entries.where((e) => e.state == 'identical').length;
  int get missing => entries.length - identical;
  int get bytes => entries.fold(0, (sum, e) => sum + e.bytes);
  factory ReplicaReport.parse(
      List<int> bytes, String institution, String project) {
    if (bytes.length > maxBytes ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(institution) ||
        RegExp(r'^__.*__$').hasMatch(institution) ||
        !RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(project)) {
      throw const FormatException('invalid replica report scope');
    }
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map ||
        data.length != 7 ||
        data['scope'] != 'academic_archive_replica_preview' ||
        data['institutionId'] != institution ||
        data['sourceProject'] != project ||
        data['approval'] is! String ||
        !ReplicaEntry.hex.hasMatch(data['approval'] as String) ||
        data['deleted'] != 0 ||
        data['entries'] is! List) {
      throw const FormatException('invalid replica report');
    }
    final raw = data['entries'] as List;
    if (raw.isEmpty || raw.length > 20) {
      throw const FormatException('invalid replica report size');
    }
    final rows = raw.map(ReplicaEntry.parse).toList();
    if (rows.map((e) => e.name).toSet().length != rows.length) {
      throw const FormatException('duplicate replica entry');
    }
    final result = ReplicaReport(institution, project,
        data['approval'] as String, List.unmodifiable(rows));
    if (result.bytes != data['bytes']) {
      throw const FormatException('invalid replica report totals');
    }
    return result;
  }
}
