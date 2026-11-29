class AcademyOperationsHealth {
  static const domains = <String, String>{
    'delivery': 'إرسال التنبيهات',
    'walletAudit': 'تدقيق المحافظ',
    'backfill': 'خطط الترحيل',
    'recommendations': 'جولات التوصيات',
    'approvals': 'طلبات إلغاء الجوائز'
  };
  static const states = <String, String>{
    'queued': 'منتظرة',
    'sending': 'قيد الإرسال',
    'accepted': 'مقبولة لدى المزود',
    'skipped': 'متجاوزة',
    'failed': 'فاشلة',
    'running': 'قيد التنفيذ',
    'complete': 'مكتملة',
    'cancelled': 'ملغاة',
    'stale': 'متقادمة',
    'repaired': 'مسوّاة',
    'invalid': 'غير سليمة',
    'ready': 'جاهزة',
    'pending': 'بانتظار المراجعة',
    'executing': 'قيد المعالجة',
    'capped': 'بلغت الحد',
    'scanning': 'قيد الفحص',
    'approved': 'معتمدة',
    'rejected': 'مرفوضة',
    'expired': 'منتهية'
  };
  static const domainStates = <String, List<String>>{
    'delivery': ['queued', 'sending', 'accepted', 'skipped', 'failed'],
    'walletAudit': [
      'running',
      'complete',
      'cancelled',
      'stale',
      'repaired',
      'invalid'
    ],
    'backfill': [
      'ready',
      'pending',
      'executing',
      'complete',
      'cancelled',
      'capped'
    ],
    'recommendations': ['scanning', 'complete', 'cancelled', 'capped'],
    'approvals': ['pending', 'approved', 'rejected', 'cancelled', 'expired']
  };
  final String institutionId;
  final int observedAtMs;
  final Map<String, OperationsHealthGroup> groups;
  const AcademyOperationsHealth(
      this.institutionId, this.observedAtMs, this.groups);
  bool get partial => groups.values.any((g) => g.status != 'available');
  static AcademyOperationsHealth parse(Map<String, dynamic> r, String inst) {
    final time = r['observedAtMs'], raw = r['groups'];
    if (r['scope'] != 'institution_operations_health_stored_counts' ||
        r['institutionId'] != inst ||
        time is! int ||
        time <= 0 ||
        raw is! Map ||
        raw.length != domains.length) {
      throw const FormatException('health');
    }
    final groups = <String, OperationsHealthGroup>{};
    for (final k in domains.keys) {
      final g = raw[k];
      if (g is! Map) throw const FormatException('group');
      groups[k] = OperationsHealthGroup.parse(g, domainStates[k]!);
    }
    final result =
        AcademyOperationsHealth(inst, time, Map.unmodifiable(groups));
    if (r['partial'] != result.partial) throw const FormatException('partial');
    return result;
  }
}

class OperationsHealthGroup {
  final String status;
  final int? total, attention, unclassified;
  final Map<String, int> states;
  const OperationsHealthGroup(
      this.status, this.total, this.attention, this.unclassified, this.states);
  static OperationsHealthGroup parse(Map r, List<String> expected) {
    final s = r['status'];
    if (s == 'unavailable') {
      return const OperationsHealthGroup('unavailable', null, null, null, {});
    }
    final total = r['total'],
        attention = r['attention'],
        u = r['unclassified'],
        raw = r['states'];
    if (!['available', 'inconsistent'].contains(s) ||
        total is! int ||
        total < 0 ||
        raw is! Map ||
        raw.length != expected.length ||
        u != null && (u is! int || u < 0) ||
        attention != null &&
            (attention is! int || attention < 0 || attention > total)) {
      throw const FormatException('health counts');
    }
    final states = <String, int>{};
    for (final k in expected) {
      final n = raw[k];
      if (n is! int || n < 0) throw const FormatException('health state');
      states[k] = n;
    }
    final sum = states.values.fold<int>(0, (a, b) => a + b);
    if ((sum > total ? null : total - sum) != u ||
        s == 'available' && (u != 0 || attention == null) ||
        s == 'inconsistent' && attention != null) {
      throw const FormatException('partition');
    }
    return OperationsHealthGroup(s as String, total, attention as int?,
        u as int?, Map.unmodifiable(states));
  }
}
