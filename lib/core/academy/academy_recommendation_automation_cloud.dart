import 'academy_recommendation_automation.dart';
import 'academy_recommendation_student_cloud.dart';

class AcademyRecommendationAutomationCloud {
  final AcademyRecommendationStudentCloud cloud;
  const AcademyRecommendationAutomationCloud(this.cloud);
  Future<AcademyRecommendationAutomationResponse> request(
      String action, AcademyRecommendationAutomationResponse? before) async {
    final fields = <String, dynamic>{'action': action};
    if (action != 'get') {
      if (before == null || before.currentJobId == null) {
        throw StateError('job');
      }
      fields.addAll({
        'jobId': before.currentJobId,
        'expectedRevision': before.control?.revision ?? 0
      });
    }
    final r = AcademyRecommendationAutomationResponse.parse(
        await cloud.call('academyRecommendationAutomation', fields),
        cloud.institutionId);
    if (action != 'get') {
      final control = r.control;
      if (before == null ||
          control == null ||
          control.jobId != before.currentJobId ||
          control.revision != (before.control?.revision ?? 0) + 1 ||
          control.enabled != (action == 'enable')) {
        throw const FormatException('automation result');
      }
    }
    return r;
  }
}
