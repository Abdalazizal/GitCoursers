import '../../app/widgets/academy_app_bar.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/academy/learning_hall_policy_cloud.dart';
import '../../core/security/academy_firebase.dart';

import '../../core/errors/academy_error_text.dart';

/// Student-facing, live approved lesson policy after independently checked enrollment.
class LearningHallStudentRightsScreen extends StatefulWidget {
  const LearningHallStudentRightsScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.lessonId,
      required this.cohortId});
  final String institutionId, courseId, lessonId, cohortId;
  @override
  State<LearningHallStudentRightsScreen> createState() => _RightsState();
}

class _RightsState extends State<LearningHallStudentRightsScreen> {
  Map<String, dynamic>? _policy;
  String _error = '', _identity = '';
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
      _policy = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null ||
          !user.emailVerified ||
          (_identity.isNotEmpty && _identity != user.uid)) {
        throw StateError('يتطلب حساب طالب موثقًا وثابتًا');
      }
      final claims = (await user.getIdTokenResult()).claims;
      if (claims?['role'] != 'student' ||
          claims?['institutionId'] != widget.institutionId) {
        throw StateError('تم تغيير الحساب أو المؤسسة');
      }
      _identity = user.uid;
      await ensureAcademyAppCheck();
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningHallPolicy')
              .call({
        'institutionId': widget.institutionId,
        'courseId': widget.courseId,
        'lessonId': widget.lessonId,
        'cohortId': widget.cohortId,
        'action': 'get'
      });
      final policy = LearningHallPolicyCloud.parseEffective(response.data);
      if (policy == null) {
        throw StateError('رفض قراءة سياسة غير مطابقة لعقد البيانات');
      }
      if (mounted) setState(() => _policy = policy);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل السياسة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
      appBar: AcademyAppBar(title: const Text('حقوق الوصول للدرس'), actions: [
        IconButton(
            tooltip: 'تحديث',
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh))
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'الإعدادات التالية معتمدة مؤسسيًا وتُقرأ بعد التحقق من تسجيلك. '
            'لا تمنحك هذه الشاشة حقًا إضافيًا لفتح درس أو اجتياز اختبار.'),
        if (_busy) const LinearProgressIndicator(),
        if (_error.isNotEmpty)
          SelectableText(_error,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (_policy != null) ...[
          Text(
              'مراجعة الدورة: ${_policy!['courseRevision']} • الدرس: ${_policy!['lessonRevision']}'),
          for (final entry in LearningHallPolicyCloud.flags.entries)
            ListTile(
                leading: Icon(
                    _policy!['settings'][entry.key] == true
                        ? Icons.check_circle_outline
                        : Icons.block_outlined,
                    color: _policy!['settings'][entry.key] == true
                        ? Colors.green
                        : null),
                title: Text(entry.value),
                subtitle: Text(_policy!['settings'][entry.key] == true
                    ? 'مسموح'
                    : 'مقيد')),
          const Divider(),
          Text('أقصى سرعة: ${_policy!['settings']['maxPlaybackSpeed']}x'),
          Text(
              'الحد اليومي لإصدار روابط الملفات: ${_policy!['settings']['maxDownloads']}'),
          Text(
              'مدة الدراسة دون اتصال: ${_policy!['settings']['offlineDays']} يومًا'),
          Text('حجم الملف: ${_policy!['settings']['maxFileMiB']} MiB'),
        ],
      ]));
}
