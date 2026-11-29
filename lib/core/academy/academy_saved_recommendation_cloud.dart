import 'academy_recommendation_student_cloud.dart';
import 'academy_saved_recommendation_response.dart';
import 'academy_saved_recommendation_snapshot.dart';
import 'academy_saved_recommendation_item.dart';

class AcademySavedRecommendationCloud {
  final AcademyRecommendationStudentCloud cloud;
  const AcademySavedRecommendationCloud(this.cloud);
  Future<AcademySavedRecommendationResponse> request(String action,
      {AcademySavedRecommendationSnapshot? snapshot,
      AcademySavedRecommendationItem? item,
      String? state}) async {
    final fields = <String, dynamic>{'action': action};
    if (action != 'get') {
      if (snapshot == null) throw StateError('snapshot');
      fields.addAll(
          {'jobId': snapshot.jobId, 'expectedRevision': snapshot.revision});
    }
    if (action == 'state') {
      if (item == null || state == null) throw StateError('item');
      fields.addAll({...item.context, 'state': state});
    }
    final r = AcademySavedRecommendationResponse.parse(
        await cloud.call('academySavedRecommendations', fields),
        cloud.institutionId);
    if (action == 'clear' && r.snapshot != null) {
      throw const FormatException('clear result');
    }
    if (action == 'state') {
      final next = r.snapshot, before = snapshot;
      if (next == null ||
          before == null ||
          item == null ||
          next.jobId != before.jobId ||
          next.revision < before.revision ||
          next.revision > before.revision + 1 ||
          !next.items.any((x) => x.key == item.key && x.state == state)) {
        throw const FormatException('state result');
      }
    }
    return r;
  }
}
