/// Shared *local* review workflow for enterprise records. No status here is a
/// legally binding approval or a substitute for authorization in a server.
/// All transitions are explicit, versioned, and provide an audit trail.
class EnterpriseWorkflow {
  static const labels = <String, String>{
    'draft': 'مسودة',
    'in_review': 'معروضة للمراجعة',
    'accepted_local': 'تمت مراجعتها محلياً',
    'rejected_local': 'تحتاج إلى تعديل',
  };

  static const next = <String, List<String>>{
    'draft': ['in_review'],
    'in_review': ['accepted_local', 'rejected_local', 'draft'],
    'accepted_local': ['draft'],
    'rejected_local': ['draft', 'in_review'],
  };

  static bool mayEdit(Map<String, dynamic> record) =>
      record['archivedAt'] == null &&
      (record['status'] == 'draft' || record['status'] == 'rejected_local');

  static Map<String, dynamic> change({
    required Map<String, dynamic> record,
    required String target,
    required String reason,
    required DateTime now,
  }) {
    final before = record['status']?.toString() ?? '';
    if (record['archivedAt'] != null) {
      throw StateError('لا يمكن تغيير حالة سجل مؤرشف');
    }
    if (!(next[before] ?? const []).contains(target)) {
      throw StateError('الانتقال من $before إلى $target غير مسموح');
    }
    if (reason.trim().length < 5) {
      throw const FormatException('أدخل سبباً موجزاً لا يقل عن خمسة أحرف');
    }
    final revision = (record['revision'] as int? ?? 0) + 1;
    final events = (record['history'] as List? ?? const [])
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
    final timestamp = now.toUtc().toIso8601String();
    events.add({
      'action': 'review_transition',
      'from': before,
      'to': target,
      'reason': reason.trim(),
      'at': timestamp,
      'revision': revision,
    });
    return {
      ...record,
      'status': target,
      'revision': revision,
      'updatedAt': timestamp,
      'history': events,
    };
  }

  static Map<String, int> counts(List<Map<String, dynamic>> records) {
    final result = <String, int>{for (final state in labels.keys) state: 0};
    for (final record in records) {
      if (record['archivedAt'] != null) continue;
      final key = record['status']?.toString();
      if (result.containsKey(key)) result[key!] = result[key]! + 1;
    }
    return result;
  }
}
