import 'academy_recommendation_walk_job.dart';

class AcademyRecommendationAutomation {
  final String jobId, outcome;
  final int revision, nextRunMs, failures;
  final bool enabled;
  const AcademyRecommendationAutomation(this.jobId, this.outcome, this.revision,
      this.nextRunMs, this.failures, this.enabled);
  static const outcomes = {
    'queued': 'مجدولة',
    'advanced': 'تقدمت',
    'paused': 'متوقفة',
    'failed': 'تعذر التشغيل',
    'finished': 'انتهت',
    'ineligible': 'الحساب غير مؤهل',
    'policy_paused': 'السياسة متوقفة',
    'stale': 'جولة غير سارية'
  };
  factory AcademyRecommendationAutomation.parse(Map r) {
    if (!AcademyRecommendationWalkJob.validId(r['jobId']) ||
        !outcomes.containsKey(r['outcome']) ||
        !AcademyRecommendationWalkJob.number(r['revision']) ||
        r['revision'] == 0 ||
        !AcademyRecommendationWalkJob.number(r['nextRunMs']) ||
        !AcademyRecommendationWalkJob.number(r['failures']) ||
        r['failures'] > 3 ||
        r['enabled'] is! bool) {
      throw const FormatException('automation');
    }
    return AcademyRecommendationAutomation(
        r['jobId'] as String,
        r['outcome'] as String,
        r['revision'] as int,
        r['nextRunMs'] as int,
        r['failures'] as int,
        r['enabled'] as bool);
  }
}

class AcademyRecommendationAutomationResponse {
  final bool allowed;
  final String? currentJobId;
  final AcademyRecommendationAutomation? control;
  const AcademyRecommendationAutomationResponse(
      this.allowed, this.currentJobId, this.control);
  factory AcademyRecommendationAutomationResponse.parse(Map r, String inst) {
    if (r['scope'] != 'own_recommendation_automation' ||
        r['institutionId'] != inst ||
        r['allowed'] is! bool ||
        (r['currentJobId'] != null &&
            !AcademyRecommendationWalkJob.validId(r['currentJobId']))) {
      throw const FormatException('automation scope');
    }
    return AcademyRecommendationAutomationResponse(
        r['allowed'] as bool,
        r['currentJobId'] as String?,
        r['control'] == null
            ? null
            : AcademyRecommendationAutomation.parse(r['control'] as Map));
  }
}
