/// Filters for the day plan. Kind comes from the plan task behind a session; source tells linked
/// sessions (created from a task) apart from standalone ones.
class DayPlanFilters {
  static const kinds = {
    'all': 'كل الأنواع',
    'manual': 'مهام يدوية',
    'learning': 'من مخطط التعلم'
  };
  static const sources = {
    'all': 'كل المصادر',
    'linked': 'مرتبطة بمهمة',
    'standalone': 'جلسات مستقلة'
  };

  /// 'manual' or 'learning' for a session linked to a plan task; null when no task is linked.
  static String? activityKind(
      Map<String, dynamic> session, List<Map<String, dynamic>> plan) {
    final planId = session['sourcePlanId']?.toString();
    if (planId == null) return null;
    final task = plan.where((t) => t['id']?.toString() == planId).toList();
    if (task.isEmpty) return null;
    return (task.first['nodeId']?.toString() ?? '').startsWith('manual:')
        ? 'manual'
        : 'learning';
  }

  static bool matchesSource(Map<String, dynamic> session, String source) =>
      switch (source) {
        'linked' => session['sourcePlanId'] != null,
        'standalone' => session['sourcePlanId'] == null,
        _ => true,
      };
}
