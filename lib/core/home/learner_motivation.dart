/// Local, rule-based encouragement. It never fabricates achievements.
class LearnerMotivation {
  const LearnerMotivation._();
  static String message(
      {required int done,
      required int total,
      required int weekly,
      required int overdue}) {
    if (total <= 0) {
      return 'رحلتك تبدأ بخطوة صغيرة. أضف درسًا أو مهمة قصيرة اليوم.';
    }
    if (overdue > 0) {
      return 'تقدر تبدأ بمهمة واحدة من $overdue مهام متأخرة وتستعيد انتظامك.';
    }
    if (done <= 0) return 'لديك خطة جاهزة؛ أنجز أول مهمة وسجّل تقدمك الحقيقي.';
    if (weekly > 0) {
      return 'إنجاز جميل: أكملت $weekly مهام هذا الأسبوع. واصل بخطوة تناسب وقتك.';
    }
    return 'أنجزت $done من $total عناصر. يمكنك المتابعة بالوتيرة التي تناسبك.';
  }
}
