/// Aggregate report contract. Counts are stored-state indicators, not verified
/// certificates, unique students, financial balances or a transactional snapshot.
class AcademyEnterpriseReport {
  static const scope =
      'institution_stored_operational_counts_not_verified_records';
  static const metricLabels = <String, Map<String, String>>{
    'wallets': {
      'wallets': 'المحافظ المسجلة',
      'large': 'أكثر من 2000 إيصال حسب العداد',
      'empty': 'العداد صفر',
      'extendedLimit': 'أكثر من 100 ألف إيصال حسب العداد'
    },
    'jobs': {
      'total': 'المهام الحالية',
      'running': 'قيد التنفيذ',
      'complete': 'مكتملة',
      'cancelled': 'ملغاة',
      'stale': 'متقادمة',
      'repaired': 'تمت تسويتها',
      'invalid': 'غير سليمة',
      'automatic': 'آلية وقيد التنفيذ',
      'pastDeadline': 'قيد التنفيذ بعد المهلة',
      'unclassified': 'حالات غير مصنفة'
    },
    'certificates': {
      'total': 'الإفادات المسجلة',
      'active': 'حالة نشطة مخزنة',
      'revoked': 'ملغاة',
      'issuedInRange': 'صادرة خلال الفترة',
      'grants': 'سجلات رموز المشاركة',
      'storedActiveGrants': 'رموز بحالة نشطة مخزنة',
      'expiredActiveGrants': 'رموز نشطة منتهية زمنيًا',
      'revokedGrants': 'رموز بحالة ملغاة مخزنة',
      'unclassified': 'إفادات غير مصنفة',
      'unclassifiedGrants': 'رموز غير مصنفة'
    },
    'approvals': {
      'total': 'طلبات الإلغاء الحالية',
      'pending': 'معلقة',
      'approved': 'معتمدة',
      'rejected': 'مرفوضة',
      'cancelled': 'ملغاة',
      'expired': 'منتهية',
      'pastDeadline': 'معلقة بعد المهلة',
      'requestedInRange': 'مقدمة خلال الفترة',
      'unclassified': 'حالات غير مصنفة'
    },
    'backfill': {
      'total': 'عمليات ترحيل إداري مسجلة',
      'inRange': 'عمليات خلال الفترة'
    },
  };
  static const groupLabels = {
    'wallets': 'المحافظ',
    'jobs': 'مهام التدقيق',
    'certificates': 'الإفادات ورموز المشاركة',
    'approvals': 'موافقات إلغاء الجوائز',
    'backfill': 'الترحيل التاريخي'
  };
  final String institutionId;
  final int days, fromMs, toMs;
  final Map<String, Map<String, int?>?> groups;
  final Set<String> inconsistent;
  const AcademyEnterpriseReport._(this.institutionId, this.days, this.fromMs,
      this.toMs, this.groups, this.inconsistent);
  bool get partial =>
      inconsistent.isNotEmpty || groups.values.any((g) => g == null);
  static AcademyEnterpriseReport parse(
      Map<String, dynamic> data, String institutionId, int days) {
    Never fail() => throw const FormatException('عقد التقرير غير مطابق');
    final from = data['fromMs'], to = data['toMs'], raw = data['groups'];
    if (data['scope'] != scope ||
        data['institutionId'] != institutionId ||
        data['days'] != days ||
        ![7, 30, 90].contains(days) ||
        from is! int ||
        to is! int ||
        from < 0 ||
        to - from != days * 86400000 ||
        raw is! Map ||
        raw.length != metricLabels.length) {
      fail();
    }
    final groups = <String, Map<String, int?>?>{}, inconsistent = <String>{};
    for (final entry in metricLabels.entries) {
      final g = raw[entry.key];
      if (g is! Map) fail();
      if (g['status'] == 'unavailable') {
        groups[entry.key] = null;
        continue;
      }
      final v = g['values'];
      if (g['status'] != 'available' ||
          g['inconsistent'] is! bool ||
          v is! Map ||
          v.length != entry.value.length) {
        fail();
      }
      if (g['inconsistent'] == true) inconsistent.add(entry.key);
      final counts = <String, int?>{};
      for (final key in entry.value.keys) {
        if (!v.containsKey(key)) fail();
        final n = v[key];
        if (n == null &&
            g['inconsistent'] == true &&
            key.startsWith('unclassified')) {
          counts[key] = null;
          continue;
        }
        if (n is! int || n < 0) fail();
        counts[key] = n;
      }
      groups[entry.key] = Map.unmodifiable(counts);
    }
    final result = AcademyEnterpriseReport._(institutionId, days, from, to,
        Map.unmodifiable(groups), Set.unmodifiable(inconsistent));
    if (data['partial'] != result.partial) fail();
    return result;
  }
}
