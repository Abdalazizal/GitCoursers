import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/academy/learning_hall_report_csv.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Institutional operational counts only: never verified attendance or grades.
class LearningHallInsightsScreen extends StatefulWidget {
  const LearningHallInsightsScreen({super.key});
  @override
  State<LearningHallInsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends State<LearningHallInsightsScreen> {
  final _cohortId = TextEditingController();
  final _lessonId = TextEditingController();
  final _assetHash = TextEditingController();
  Map<String, dynamic>? _cohortReport;
  bool _cohortBusy = false;
  String _cohortError = '';
  static final _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  static final _hashPattern = RegExp(r'^[a-f0-9]{64}$');

  @override
  void dispose() {
    _cohortId.dispose();
    _lessonId.dispose();
    _assetHash.dispose();
    super.dispose();
  }

  Future<void> _loadCohort() async {
    if (_cohortBusy) return;
    final cohort = _cohortId.text.trim();
    final lesson = _lessonId.text.trim();
    final hash = _assetHash.text.trim();
    if (!_idPattern.hasMatch(cohort) ||
        !_idPattern.hasMatch(lesson) ||
        !_hashPattern.hasMatch(hash)) {
      setState(() => _cohortError =
          'أدخل معرف الشعبة والدرس وبصمة SHA-256 من سجل الوسيط المعتمد.');
      return;
    }
    setState(() {
      _cohortBusy = true;
      _cohortError = '';
      _cohortReport = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم حساب مسؤول موثق');
      }
      final claims = (await user.getIdTokenResult()).claims;
      final institution = claims?['institutionId'];
      if (claims?['role'] != 'admin' ||
          institution is! String ||
          !_idPattern.hasMatch(institution)) {
        throw StateError('صلاحية المسؤول المؤسسي مطلوبة');
      }
      await ensureAcademyAppCheck();
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningHallCohortAnalytics')
              .call(<String, dynamic>{
        'institutionId': institution,
        'cohortId': cohort,
        'lessonId': lesson,
        'assetSha256': hash,
      });
      if (response.data is! Map) {
        throw const FormatException('استجابة غير صالحة');
      }
      final result = Map<String, dynamic>.from(response.data as Map);
      if (result['scope'] != 'private_non_official_cohort' ||
          result['suppressed'] is! bool ||
          result['lessonId'] != lesson ||
          result['cohortId'] != cohort ||
          (result['suppressed'] == false &&
              (result['denominator'] is! int ||
                  result['startedStudents'] is! int ||
                  result['nearEndStudents'] is! int ||
                  result['startedPercent'] is! num ||
                  result['nearEndPercent'] is! num))) {
        throw const FormatException('تقرير الشعبة لا يطابق العقد المتوقع');
      }
      if (mounted) setState(() => _cohortReport = result);
    } catch (e) {
      if (mounted) setState(() => _cohortError = describeError(e));
    } finally {
      if (mounted) setState(() => _cohortBusy = false);
    }
  }

  Future<void> _copyCohortCsv() async {
    final report = _cohortReport;
    if (report == null || report['suppressed'] != false) return;
    try {
      final csv = buildLearningHallCohortCsv(report);
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم نسخ تقرير CSV غير الرسمي؛ يمكن حفظه كملف CSV.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر تصدير التقرير: ${describeError(e)}')));
      }
    }
  }

  bool _busy = false;
  String _error = '';
  Map<String, dynamic>? _data;
  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم حساب مسؤول موثق');
      }
      final claims = (await user.getIdTokenResult()).claims;
      final institution = claims?['institutionId'];
      if (claims?['role'] != 'admin' ||
          institution is! String ||
          institution.isEmpty) {
        throw StateError('التقرير مخصص لمسؤول المؤسسة');
      }
      await ensureAcademyAppCheck();
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningHallInsights')
              .call(<String, dynamic>{
        'institutionId': institution,
        'action': 'summary',
      });
      if (response.data is! Map) throw const FormatException('رد غير صالح');
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['scope'] != 'operational_non_official' ||
          data['discussion'] is! Map ||
          data['scheduledSessionRecords'] is! int ||
          data['reportedItems'] is! int) {
        throw const FormatException('تعذر التحقق من التقرير');
      }
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = describeError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('تحليلات قاعة التعلم'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث',
                      onPressed: _busy ? null : _refresh,
                      icon: const Icon(Icons.refresh)),
                ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'إحصاءات تشغيلية للمناقشات والجلسات. لا تمثل حضورًا معتمدًا أو درجات أو إكمالًا.'),
              if (_busy) const LinearProgressIndicator(),
              if (_error.isNotEmpty) SelectableText(_error),
              const Divider(height: 32),
              Text('مؤشرات مشاهدة درس لشعبة',
                  style: Theme.of(context).textTheme.titleLarge),
              const Text(
                  'قراءة خاصة وغير رسمية. يجب إدخال بصمة الوسيط SHA-256 المعتمدة؛ لا تُستنتج من رابط الفيديو.'),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _cohortId,
                  decoration: const InputDecoration(
                      labelText: 'معرف الشعبة', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _lessonId,
                  decoration: const InputDecoration(
                      labelText: 'معرف الدرس', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(
                  controller: _assetHash,
                  maxLength: 64,
                  decoration: const InputDecoration(
                      labelText: 'بصمة الوسيط SHA-256 (64 رمزًا)',
                      border: OutlineInputBorder())),
              FilledButton.icon(
                  onPressed: _cohortBusy ? null : _loadCohort,
                  icon: const Icon(Icons.bar_chart),
                  label: const Text('تحميل مؤشرات الشعبة')),
              if (_cohortBusy) const LinearProgressIndicator(),
              if (_cohortError.isNotEmpty) SelectableText(_cohortError),
              if (_cohortReport != null && _cohortReport!['suppressed'] == true)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                            'حُجبت النتائج لحماية خصوصية الشعبة الصغيرة.'))),
              if (_cohortReport != null &&
                  _cohortReport!['suppressed'] == false) ...[
                ListTile(
                    title: const Text('الطلاب المسجلون دون تكرار'),
                    trailing: Text('${_cohortReport!['denominator']}')),
                ListTile(
                    title: const Text('بدأوا مشاهدة الفيديو'),
                    trailing: Text(
                        '${_cohortReport!['startedStudents']} (${_cohortReport!['startedPercent']}%)')),
                ListTile(
                    title: const Text('وصلوا إلى 90% من موضع الفيديو'),
                    trailing: Text(
                        '${_cohortReport!['nearEndStudents']} (${_cohortReport!['nearEndPercent']}%)')),
                ListTile(
                    title: const Text('الطلاب ذوو نقاط مشاهدة مسجلة'),
                    trailing: Text('${_cohortReport!['observedStudents']}')),
                ListTile(
                    title: const Text('متوسط موضع التشغيل المسجل'),
                    trailing: Text(
                        '${_cohortReport!['meanObservedPositionPercent']}%')),
                OutlinedButton.icon(
                    onPressed: _copyCohortCsv,
                    icon: const Icon(Icons.copy_all),
                    label: const Text('نسخ تقرير CSV')),
                const Text(
                    'موضع التشغيل لا يثبت مشاهدة متصلة أو حضورًا أو إتقانًا أو إنجازًا رسميًا.'),
              ],
              if (_data != null) ...[
                const SizedBox(height: 12),
                Text('تاريخ القراءة: ${_data!['generatedAt'] ?? ''}'),
                for (final status in const <String, String>{
                  'pending': 'بانتظار المراجعة',
                  'published': 'منشورة',
                  'rejected': 'مرفوضة',
                  'hidden': 'مخفية',
                  'deleted': 'محذوفة',
                }.entries)
                  ListTile(
                      title: Text(status.value),
                      trailing: Text(
                          '${(_data!['discussion'] as Map)[status.key] ?? 0}')),
                ListTile(
                    title: const Text('سجلات الجلسات المجدولة'),
                    trailing: Text('${_data!['scheduledSessionRecords']}')),
                ListTile(
                    title: const Text('بلاغات المناقشات'),
                    trailing: Text('${_data!['reportedItems']}')),
              ],
            ])),
      );
}
