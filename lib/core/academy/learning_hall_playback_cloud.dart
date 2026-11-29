import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// Private playback bookmarks only. Never use these for official completion,
/// attendance, assessment or grading.
class LearningHallPlaybackCloud {
  LearningHallPlaybackCloud({FirebaseFunctions? functions})
      : _functions =
            functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  static final _sha = RegExp(r'^[a-f0-9]{64}$');

  static void validateIdentity(
      {required String institutionId,
      required String cohortId,
      required String lessonId,
      required String assetSha256}) {
    if (!_id.hasMatch(institutionId) ||
        !_id.hasMatch(cohortId) ||
        !_id.hasMatch(lessonId) ||
        !_sha.hasMatch(assetSha256)) {
      throw ArgumentError('Invalid learning hall playback identity');
    }
  }

  Future<Map<String, dynamic>> read(
      {required String institutionId,
      required String cohortId,
      required String lessonId,
      required String assetSha256}) async {
    validateIdentity(
        institutionId: institutionId,
        cohortId: cohortId,
        lessonId: lessonId,
        assetSha256: assetSha256);
    final result =
        await _functions.sessionCallable('academyLearningHallPlayback').call({
      'institutionId': institutionId,
      'cohortId': cohortId,
      'lessonId': lessonId,
      'assetSha256': assetSha256,
      'action': 'read',
    });
    return _response(result.data);
  }

  Future<Map<String, dynamic>> save(
      {required String institutionId,
      required String cohortId,
      required String lessonId,
      required String assetSha256,
      required String studentId,
      required int positionMs,
      required int durationMs,
      required int revision,
      bool completed = false}) async {
    validateIdentity(
        institutionId: institutionId,
        cohortId: cohortId,
        lessonId: lessonId,
        assetSha256: assetSha256);
    if (!_id.hasMatch(studentId) ||
        durationMs <= 0 ||
        durationMs > 86400000 ||
        positionMs < 0 ||
        positionMs > durationMs ||
        revision < 0) {
      throw ArgumentError('Invalid playback checkpoint');
    }
    final result =
        await _functions.sessionCallable('academyLearningHallPlayback').call({
      'institutionId': institutionId,
      'cohortId': cohortId,
      'lessonId': lessonId,
      'assetSha256': assetSha256,
      'action': 'save',
      'checkpoint': {
        'studentId': studentId,
        'lessonId': lessonId,
        'assetSha256': assetSha256,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'updatedAtMs': DateTime.now().toUtc().millisecondsSinceEpoch,
        'revision': revision,
        'completed': completed,
      },
    });
    return _response(result.data);
  }

  static Map<String, dynamic> _response(dynamic value) {
    if (value is! Map || value['scope'] != 'unverified_private_playback') {
      throw const FormatException('Unexpected playback server response');
    }
    return Map<String, dynamic>.from(value);
  }
}
