import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class StudioCloudMetricValue {
  const StudioCloudMetricValue(this.value, this.checkedAt);
  final num value;
  final DateTime checkedAt;
}

/// A strictly account-scoped, server-published metrics stream. Clients cannot
/// write to this document under firestore.rules. Unavailable != zero.
class StudioCloudMetrics {
  StudioCloudMetrics({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  static const fields = <String, String>{
    'cloud_tasks': 'tasksCount',
    'cloud_completed': 'completedTasks',
    'cloud_average_score': 'averageScore',
    'cloud_courses': 'activeCourses',
  };

  static StudioCloudMetricValue? parse(Map<String, dynamic>? data,
      String source, String expectedUid, DateTime now) {
    final field = fields[source];
    if (field == null ||
        data == null ||
        data['ownerUid'] != expectedUid ||
        data['schemaVersion'] != 1 ||
        data['updatedAt'] is! Timestamp) {
      return null;
    }
    final timestamp = (data['updatedAt'] as Timestamp).toDate().toUtc();
    final age = now.toUtc().difference(timestamp);
    if (age.isNegative || age > const Duration(hours: 24)) return null;
    final raw = data[field];
    if (raw is! num || !raw.isFinite || raw < 0 || raw > 100000) return null;
    if (field != 'averageScore' && raw != raw.roundToDouble()) return null;
    if (field == 'averageScore' && raw > 100) return null;
    return StudioCloudMetricValue(raw, timestamp);
  }

  Stream<StudioCloudMetricValue?> watch(String source) {
    if (!fields.containsKey(source)) {
      throw const FormatException('مصدر بيانات غير معتمد.');
    }
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('يلزم حساب موثّق لقراءة المؤشرات المؤسسية.');
    }
    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('studio_metrics')
        .doc('current')
        .snapshots()
        .map((snapshot) =>
            parse(snapshot.data(), source, user.uid, DateTime.now()));
  }
}
