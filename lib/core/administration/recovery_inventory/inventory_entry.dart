class RecoveryInventoryEntry {
  const RecoveryInventoryEntry(
      {required this.name,
      required this.status,
      required this.decision,
      this.day,
      this.records});
  final String name, status, decision;
  final String? day;
  final int? records;
  bool get verified => status == 'verified';
  static const decisions = {
    'recent',
    'minimum_distinct_snapshots',
    'review_candidate',
    'inventory_hold',
    'hold_unverified'
  };
  static const statuses = {
    'verified',
    'invalid_name_or_type',
    'scope_or_fingerprint_mismatch',
    'unverified',
    'budget_exceeded'
  };
  factory RecoveryInventoryEntry.fromJson(Map<String, dynamic> m) {
    final name = m['name'], status = m['status'], decision = m['decision'];
    if (name is! String ||
        name.length > 255 ||
        name.isEmpty ||
        name.contains(RegExp(r'[\x00-\x1f/\\]')) ||
        status is! String ||
        !statuses.contains(status) ||
        decision is! String ||
        !decisions.contains(decision)) {
      throw const FormatException('invalid inventory entry');
    }
    if (status == 'verified') {
      final day = m['day'], records = m['records'], fp = m['fingerprint'];
      if (day is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
          records is! int ||
          records < 0 ||
          records > 6000 ||
          fp is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(fp) ||
          name != 'academic-$day-$fp.shcaenc' ||
          decision == 'hold_unverified') {
        throw const FormatException('invalid verified entry');
      }
      final date = DateTime.tryParse(day);
      if (date == null || date.toIso8601String().substring(0, 10) != day) {
        throw const FormatException('invalid day');
      }
      return RecoveryInventoryEntry(
          name: name,
          status: status,
          decision: decision,
          day: day,
          records: records);
    }
    if (decision != 'hold_unverified') {
      throw const FormatException('invalid unverified decision');
    }
    return RecoveryInventoryEntry(
        name: name, status: status, decision: decision);
  }
}
