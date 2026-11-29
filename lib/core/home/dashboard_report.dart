/// Plain-text weekly summary from local records. It states its source and does not claim mastery.
class DashboardReport {
  static String build({
    required int thisWeek,
    required int previousWeek,
    required int overdue,
    required List<String> weakSubjects,
    required int threshold,
  }) {
    return [
      'تقرير لوحة الطالب (من السجلات المحلية)',
      'إنجازات هذا الأسبوع: $thisWeek',
      'إنجازات الأسبوع السابق: $previousWeek',
      'المهام المتأخرة: $overdue',
      weakSubjects.isEmpty
          ? 'لا توجد مواد أقل من $threshold% في التذكر الذاتي.'
          : 'مواد أقل من $threshold% في التذكر الذاتي: ${weakSubjects.join('، ')}.',
      'التذكر الذاتي ليس قياساً لإتقان مؤكد.',
    ].join('\n');
  }
}
