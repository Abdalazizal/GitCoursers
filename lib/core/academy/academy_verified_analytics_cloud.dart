import '../security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Official evidence is a separate server result, never an annotation on
/// local LessonProgress or a score computed by the client.
class AcademyVerifiedAnalyticsReport {
  const AcademyVerifiedAnalyticsReport(
      {required this.institutionId,
      required this.asOf,
      required this.status,
      required this.fields,
      required this.specializations});
  final String institutionId;
  final DateTime asOf;
  final String status;
  final List<Map<String, dynamic>> fields;
  final List<Map<String, dynamic>> specializations;

  static AcademyVerifiedAnalyticsReport parse(
      dynamic input, String expectedInstitution,
      {DateTime? now}) {
    if (input is! Map) {
      throw const FormatException('استجابة الدليل الخادمي غير صالحة');
    }
    final data = Map<String, dynamic>.from(input);
    final receivedAt = DateTime.tryParse(data['asOf']?.toString() ?? '');
    final age = receivedAt == null
        ? null
        : (now ?? DateTime.now()).toUtc().difference(receivedAt.toUtc());
    final supportedSource = (data['schemaVersion'] == 2 &&
            data['source'] == 'institutional_approved_evidence') ||
        (data['schemaVersion'] == 1 &&
            data['source'] == 'verified_academy_evidence');
    if (!supportedSource ||
        data['scope'] != 'institution' ||
        data['institutionId'] != expectedInstitution ||
        data['partial'] != false ||
        !['available', 'unavailable'].contains(data['status']) ||
        data['suppressionMinimum'] != 5 ||
        age == null ||
        age < const Duration(minutes: -5) ||
        age > const Duration(minutes: 5)) {
      throw const FormatException(
          'تعذر تأكيد مصدر المؤشرات المؤسسية أو حداثتها');
    }
    List<Map<String, dynamic>> verifyRows(dynamic raw) {
      if (raw is! List || raw.length > 250) {
        throw const FormatException('قائمة المؤشرات الخادمية غير صالحة');
      }
      final seen = <String>{};
      final parsed = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is! Map) throw const FormatException('سجل مؤسسة غير صالح');
        final row = Map<String, dynamic>.from(item);
        final id = row['id'];
        if (id is! String ||
            id.isEmpty ||
            !seen.add(id) ||
            row['title'] is! String ||
            !['available', 'suppressed', 'unavailable']
                .contains(row['status'])) {
          throw const FormatException('مؤشر مؤسسة غير متطابق');
        }
        final metrics = row['metrics'];
        if (row['status'] != 'available' && metrics != null) {
          throw const FormatException('تسرب إحصاءات مجموعة محجوبة');
        }
        if (row['status'] == 'available') {
          if (metrics is! Map) {
            throw const FormatException('قيم المؤشر غير صالحة');
          }
          final m = Map<String, dynamic>.from(metrics);
          for (final key in [
            'students',
            'assessments',
            'passedAssessments',
            'achievements'
          ]) {
            if (m[key] is! int || (m[key] as int) < 0) {
              throw const FormatException('عدد مؤسسي غير صالح');
            }
          }
          if ((m['students'] as int) < 5 ||
              (m['passedAssessments'] as int) > (m['assessments'] as int) ||
              (m['averageScore'] != null &&
                  (m['averageScore'] is! num ||
                      !(m['averageScore'] as num).isFinite ||
                      (m['averageScore'] as num) < 0 ||
                      (m['averageScore'] as num) > 100))) {
            throw const FormatException('مؤشر درجات غير متسق');
          }
          row['metrics'] = m;
        }
        parsed.add(row);
      }
      return parsed;
    }

    return AcademyVerifiedAnalyticsReport(
        institutionId: expectedInstitution,
        asOf: receivedAt!.toUtc(),
        status: data['status'] as String,
        fields: verifyRows(data['fields']),
        specializations: verifyRows(data['specializations']));
  }
}

class AcademyVerifiedAnalyticsCloud {
  AcademyVerifiedAnalyticsCloud(
      {FirebaseAuth? auth, FirebaseFunctions? functions})
      : _auth = auth ?? FirebaseAuth.instance,
        _functions =
            functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  Future<AcademyVerifiedAnalyticsReport> fetch() async {
    final user = _auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw StateError('يلزم حساب مؤسسي مع بريد إلكتروني مؤكد');
    }
    final token = await user.getIdTokenResult(true);
    final institution = token.claims?['institutionId'];
    if (institution is! String ||
        institution.isEmpty ||
        token.claims?['role'] != 'admin') {
      throw StateError('المؤشرات المعتمدة متاحة لمسؤول المؤسسة فقط');
    }
    final response = await _functions
        .sessionCallable('academyVerifiedAnalytics',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 30)))
        .call(<String, dynamic>{'institutionId': institution});
    return AcademyVerifiedAnalyticsReport.parse(response.data, institution);
  }
}
