/// Read-only decision support for the performance indicators screen.
/// Values come from the same scoped, persisted records as the displayed KPIs.
class PerformanceDashboardInsights {
  static int? completionPercent(Map<String, int> counts) {
    final planned = counts['planned'] ?? 0;
    if (planned <= 0) return null;
    final achieved = (counts['achieved'] ?? 0).clamp(0, planned);
    return (achieved * 100 / planned).round();
  }

  static List<Map<String, String>> recommendations({
    required Map<String, int> counts,
    required int? selfAverage,
    required int warningThreshold,
    required bool tasksVisible,
    required bool lessonsVisible,
    required bool assessmentsVisible,
  }) {
    final items = <Map<String, String>>[];
    final planned = counts['planned'] ?? 0;
    final achieved = counts['achieved'] ?? 0;
    if (tasksVisible && planned > achieved) {
      items.add({
        'title': 'راجع المهام غير المكتملة',
        'detail':
            '${planned - achieved} من أصل $planned مهمة مجدولة في الفترة لم تُنجز بعد. راجع الخطة الدراسية.'
      });
    }
    if (assessmentsVisible &&
        selfAverage != null &&
        selfAverage < warningThreshold) {
      items.add({
        'title': 'راجع نتائج التقييم الذاتي',
        'detail':
            'متوسط التقييمات الذاتية $selfAverage% دون العتبة $warningThreshold%. هذا مؤشر للمراجعة وليس حكمًا على الإتقان.'
      });
    }
    if (lessonsVisible && (counts['lessons'] ?? 0) == 0) {
      items.add({
        'title': 'راجع تقدم الدروس',
        'detail':
            'لا توجد دروس مكتملة مسجلة خلال الفترة المحددة؛ تحقق من سجل التقدم.'
      });
    }
    if (tasksVisible && planned == 0) {
      items.add({
        'title': 'خطط للمهام القادمة',
        'detail': 'لا توجد مهام مجدولة في الفترة ضمن نطاق الفلاتر الحالي.'
      });
    }
    if (items.isEmpty) {
      items.add({
        'title': 'تابع تقدمك',
        'detail':
            'لا توجد تنبيهات وفق البيانات والفلاتر الحالية. راجع التفاصيل ومصادر المؤشرات عند الحاجة.'
      });
    }
    return items;
  }
}
