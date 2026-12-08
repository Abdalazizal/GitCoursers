import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/academy/learning_hall_policy_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'learning_hall_community_screen.dart';
import 'learning_hall_insights_screen.dart';
import 'learning_hall_retention_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Governed staff control room for learning-hall licensing and experience.
/// Teacher proposals require a DIFFERENT admin; client cannot self-publish.
class LearningHallControlCenterScreen extends StatefulWidget {
  const LearningHallControlCenterScreen({super.key});
  @override
  State<LearningHallControlCenterScreen> createState() => _ControlState();
}

class _ControlState extends State<LearningHallControlCenterScreen> {
  final _course = TextEditingController(), _lesson = TextEditingController();
  final _cohort = TextEditingController();
  final _reason = TextEditingController(), _reject = TextEditingController();
  final _downloads = TextEditingController(text: '0');
  final _days = TextEditingController(text: '0');
  final _maxFile = TextEditingController(text: '24');
  Map<String, dynamic> _values = {...LearningHallPolicyCloud.defaults};
  List<Map<String, dynamic>> _pending = [];
  String _message = '', _role = '', _identity = '', _institution = '';
  int _revision = 0;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _course,
      _lesson,
      _cohort,
      _reason,
      _reject,
      _downloads,
      _days,
      _maxFile
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _auth() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_identity.isNotEmpty && _identity != user.uid)) {
      throw StateError('يجب تسجيل الدخول بحساب مؤسسي موثق وثابت');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final role = claims?['role'];
    final institution = claims?['institutionId'];
    if (!['teacher', 'admin'].contains(role) ||
        institution is! String ||
        institution.isEmpty ||
        (_institution.isNotEmpty && _institution != institution)) {
      throw StateError('التحكم متاح للمعلم والمسؤول المصرح لهما فقط');
    }
    _identity = user.uid;
    _role = role as String;
    _institution = institution;
    await ensureAcademyAppCheck();
  }

  Future<Map<String, dynamic>> _call(
      String action, Map<String, dynamic> extra) async {
    await _auth();
    final course = _course.text.trim(), lesson = _lesson.text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(course) ||
        (lesson.isNotEmpty &&
            !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(lesson))) {
      throw const FormatException(
          'أدخل معرف دورة منشورة، ومعرف درس منشور عند التخصيص');
    }
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyLearningHallPolicy')
        .call(<String, dynamic>{
      'institutionId': _institution,
      'courseId': course,
      if (lesson.isNotEmpty) 'lessonId': lesson,
      'action': action,
      ...extra,
    });
    if (result.data is! Map) throw const FormatException('رد الخادم غير صالح');
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await job();
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'لم تُنفذ العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final current =
            LearningHallPolicyCloud.parseEffective(await _call('get', {}));
        if (current == null) {
          throw const FormatException('إعدادات الخادم غير موثوقة');
        }
        final awaiting = await _call('pending', {});
        if (awaiting['requests'] is! List ||
            awaiting['revision'] is! int ||
            awaiting['settings'] is! Map) {
          throw const FormatException('قائمة الاعتماد غير صالحة');
        }
        final value = Map<String, dynamic>.from(awaiting['settings'] as Map);
        final checked = LearningHallPolicyCloud.parseEffective({
          'scope': LearningHallPolicyCloud.scope,
          'settings': value,
          'courseRevision': awaiting['revision'],
          'lessonRevision': 0,
        });
        if (checked == null) {
          throw const FormatException('سياسة الاعتماد غير صالحة');
        }
        if (!mounted) return;
        setState(() {
          _revision = awaiting['revision'] as int;
          _values = value;
          _pending = [
            for (final raw in awaiting['requests'] as List)
              if (raw is Map) Map<String, dynamic>.from(raw)
          ];
          _downloads.text = '${value['maxDownloads']}';
          _days.text = '${value['offlineDays']}';
          _maxFile.text = '${value['maxFileMiB']}';
          _message =
              'تم تحميل السياسة المعتمدة والمقترحات. لن تطبق التعديلات قبل موافقة مستقلة.';
        });
      });

  Future<void> _propose() => _run(() async {
        final config = <String, dynamic>{
          ..._values,
          'maxDownloads': int.tryParse(_downloads.text),
          'offlineDays': int.tryParse(_days.text),
          'maxFileMiB': int.tryParse(_maxFile.text)
        };
        if ((config['allowOffline'] && !config['allowDownload']) ||
            (!config['allowDownload'] && config['maxDownloads'] != 0) ||
            (config['allowDownload'] && (config['maxDownloads'] ?? 0) == 0) ||
            (!config['allowOffline'] && config['offlineDays'] != 0) ||
            (config['allowOffline'] && (config['offlineDays'] ?? 0) == 0)) {
          throw const FormatException(
              'التنزيل/دون اتصال يتطلب حدودًا متوافقة وغير صفرية');
        }
        if (LearningHallPolicyCloud.parseEffective({
              'scope': LearningHallPolicyCloud.scope,
              'settings': config,
              'courseRevision': 0,
              'lessonRevision': 0,
            }) ==
            null) {
          throw const FormatException('حدود سياسة القاعة غير صالحة');
        }
        if (_reason.text.trim().length < 12) {
          throw const FormatException(
              'سبب المقترح يجب أن يكون 12 حرفًا على الأقل');
        }
        final reply = await _call('propose', {
          'expectedRevision': _revision,
          'settings': config,
          'reason': _reason.text.trim(),
        });
        if (mounted) {
          setState(() => _message =
              'المقترح ${reply['requestId']} قيد الاعتماد؛ لم يفعّل بعد.');
        }
      });

  Future<void> _decide(Map<String, dynamic> request, String decision) =>
      _run(() async {
        if (decision == 'approve' && _role != 'admin') {
          throw StateError('اعتماد السياسة حصري لمسؤول مستقل عن مقدم الطلب');
        }
        final response = await _call('decide', {
          'requestId': request['requestId'],
          'expectedRevision': request['revision'],
          'decision': decision,
          if (decision == 'reject') 'decisionReason': _reject.text.trim(),
        });
        if (mounted) {
          setState(() => _message =
              'قرار الخادم: ${response['status']}. حدّث البيانات لرؤية السياسة.');
        }
      });

  /// Retention runs for the verified institution of an admin account only;
  /// the server checks the same again.
  Future<void> _openRetention() async {
    try {
      await _auth();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'.replaceFirst('Bad state: ', ''))));
      }
      return;
    }
    if (!mounted) return;
    if (_role != 'admin') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('إدارة الاحتفاظ متاحة لمسؤول المؤسسة فقط')));
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            LearningHallRetentionScreen(institutionId: _institution)));
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('مركز التحكم المؤسسي بقاعة التعلم'),
              actions: [
                IconButton(
                    tooltip: 'احتفاظ اليوميات الخاصة (للمسؤول)',
                    onPressed: _busy ? null : _openRetention,
                    icon: const Icon(Icons.auto_delete_outlined)),
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: _busy ? null : _load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'سياسة مستقلة لكل دورة أو درس. المعلم يقترح، والمسؤول الآخر يعتمد. '
                'حقوق المحتوى المنشور والتسجيل والمتطلبات تتحقق أيضًا في الخادم.'),
            const SizedBox(height: 12),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _course,
                decoration: const InputDecoration(
                    labelText: 'معرف الدورة المنشورة',
                    border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _lesson,
                decoration: const InputDecoration(
                    labelText:
                        'معرف الدرس (اختياري؛ اتركه فارغًا لسياسة الدورة)',
                    border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _cohort,
                decoration: const InputDecoration(
                    labelText: 'معرف الشعبة للنقاشات والجلسات المباشرة',
                    border: OutlineInputBorder())),
            OutlinedButton.icon(
              icon: const Icon(Icons.forum_outlined),
              label: const Text('إدارة نقاشات الشعبة والحصص المباشرة'),
              onPressed: _busy
                  ? null
                  : () async {
                      try {
                        await _auth();
                        final valid = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
                        if (!valid.hasMatch(_course.text.trim()) ||
                            !valid.hasMatch(_lesson.text.trim()) ||
                            !valid.hasMatch(_cohort.text.trim())) {
                          throw const FormatException(
                              'أدخل معرف الدورة والدرس والشعبة');
                        }
                        if (!mounted) return;
                        if (!context.mounted) return;
                        Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => LearningHallCommunityScreen(
                                    institutionId: _institution,
                                    courseId: _course.text.trim(),
                                    lessonId: _lesson.text.trim(),
                                    cohortId: _cohort.text.trim(),
                                    staff: true)));
                      } catch (e) {
                        if (mounted) {
                          setState(() => _message = describeError(e));
                        }
                      }
                    },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('تقارير قاعة التعلم للمسؤول'),
              onPressed: _busy
                  ? null
                  : () async {
                      try {
                        await _auth();
                        if (_role != 'admin') {
                          throw StateError('التقارير التشغيلية للمسؤول فقط');
                        }
                        if (!mounted) return;
                        if (!context.mounted) return;
                        Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const LearningHallInsightsScreen()));
                      } catch (e) {
                        if (mounted) {
                          setState(() => _message = describeError(e));
                        }
                      }
                    },
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.policy_outlined),
                label: const Text('تحميل السياسة وطلبات الاعتماد')),
            if (_busy) const LinearProgressIndicator(),
            if (_message.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: SelectableText(_message)),
            Text('مراجعة السياسة: $_revision',
                style: Theme.of(context).textTheme.titleMedium),
            for (final entry in LearningHallPolicyCloud.flags.entries)
              SwitchListTile(
                  title: Text(entry.value),
                  value: _values[entry.key] as bool? ?? false,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                            _values = {..._values, entry.key: v};
                            if (entry.key == 'allowDownload' && !v) {
                              _values['allowOffline'] = false;
                              _downloads.text = '0';
                              _days.text = '0';
                            }
                            if (entry.key == 'allowOffline' && !v) {
                              _days.text = '0';
                            }
                          })),
            AcademyDropdownFormField<double>(
              isExpanded: true,
              initialValue: (_values['maxPlaybackSpeed'] as num).toDouble(),
              decoration: const InputDecoration(
                  labelText: 'الحد الأعلى لسرعة تشغيل الوسائط'),
              items: const [1.0, 1.25, 1.5, 1.75, 2.0]
                  .map((speed) =>
                      DropdownMenuItem(value: speed, child: Text('${speed}x')))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (v) {
                      if (v != null) {
                        setState(() =>
                            _values = {..._values, 'maxPlaybackSpeed': v});
                      }
                    },
            ),
            const SizedBox(height: 10),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _downloads,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'حد طلبات روابط الملفات (0–50)')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'مدة الحفظ دون اتصال بالأيام (0–30)')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _maxFile,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'أقصى حجم ملف بالميجابايت (1–48)')),
            const SizedBox(height: 10),
            TextField(
                controller: _reason,
                maxLength: 500,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'سبب طلب تغيير السياسة (إلزامي)')),
            FilledButton.icon(
                onPressed: _busy ? null : _propose,
                icon: const Icon(Icons.send_outlined),
                label: const Text('إرسال مقترح للاعتماد')),
            const Divider(height: 32),
            Text('مراجعة الطلبات',
                style: Theme.of(context).textTheme.titleLarge),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _reject,
                decoration: const InputDecoration(
                    labelText: 'سبب رفض مقترح (8 حروف فأكثر)')),
            for (final request in _pending)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              'طلب ${request['requestId']} • ${request['status']}'),
                          Text('المقدّم: ${request['proposerUid']}'),
                          Text('السبب: ${request['reason']}'),
                          if (request['status'] == 'submitted')
                            HorizonFlow(spacing: 8, children: [
                              if (_role == 'admin' &&
                                  request['proposerUid'] != _identity)
                                FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(request, 'approve'),
                                    child: const Text('اعتماد مستقل')),
                              if (_role == 'admin' &&
                                  request['proposerUid'] != _identity)
                                OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(request, 'reject'),
                                    child: const Text('رفض مع السبب')),
                              if (request['proposerUid'] == _identity)
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(request, 'cancel'),
                                    child: const Text('إلغاء مقترحي')),
                            ]),
                        ],
                      ))),
          ]),
        ),
      );
}
