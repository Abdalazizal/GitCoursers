import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../administration/foundation_report_design.dart';
import 'assistant/assistant_cloud_client.dart';
import 'assistant/assistant_policy_model.dart';
import 'assistant/assistant_quota_status_model.dart';
import 'assistant/assistant_quota_card.dart';
import 'assistant/assistant_result_model.dart';
import 'assistant/assistant_result_panel.dart';

/// Published-source search and separately consented external assistance.
class LearningHallAssistantScreen extends StatelessWidget {
  const LearningHallAssistantScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.lessonId,
      required this.cohortId});

  final String institutionId, courseId, lessonId, cohortId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز المساعدة التعليمية',
      builder: (_) => _LearningHallAssistantScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          lessonId: lessonId,
          cohortId: cohortId));
}

class _LearningHallAssistantScreenBody extends StatefulWidget {
  const _LearningHallAssistantScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.lessonId,
      required this.cohortId});

  final String institutionId, courseId, lessonId, cohortId;

  @override
  State<_LearningHallAssistantScreenBody> createState() => _AssistantState();
}

class _AssistantState extends State<_LearningHallAssistantScreenBody> {
  final _question = TextEditingController();
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _sub;
  bool _busy = false, _consent = false, _local = true, _invalid = false;

  /// What the learner asks for: a question, a lesson summary, or
  /// self-practice questions (V6.207). All use the same policy and quota.
  String _mode = 'ask';
  String? _error;
  AssistantPolicyModel? _policy;
  AssistantQuotaStatusModel? _quota;
  AssistantResultModel? _result;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _question.clear();
          _result = null;
          _policy = null;
          _quota = null;
          _consent = false;
          _error = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _question.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_same || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _policy = null;
      _quota = null;
      _consent = false;
    });
    try {
      final r = await AssistantCloudClient(_uid!, admin: false).call(
          'academyAssistantQuotaStatus',
          {'institutionId': widget.institutionId});
      if (!mounted || !_same) return;
      setState(() {
        _quota = AssistantQuotaStatusModel.fromMap(r);
        _policy = _quota!.policy;
        _local = _policy!.localEnabled || !_policy!.externalEnabled;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(
            () => _error = 'تعذر تحميل السياسة. تحقق من اتصالك وتحديث الخادم.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    if (_busy ||
        !_same ||
        _policy == null ||
        (_local
            ? !_policy!.localEnabled
            : !_policy!.externalEnabled || !_consent)) {
      return;
    }
    final local = _local, question = _question.text.trim(), mode = _mode;
    if (mode == 'ask' && question.length < 8) {
      setState(() => _error = 'اكتب سؤالًا من ثمانية أحرف على الأقل.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await AssistantCloudClient(_uid!, admin: false).call(
          local
              ? 'academyLearningHallSourceSearch'
              : 'academyLearningHallAssistant',
          {
            'action': mode,
            'institutionId': widget.institutionId,
            'courseId': widget.courseId,
            'lessonId': widget.lessonId,
            'cohortId': widget.cohortId,
            if (mode == 'ask') 'question': question,
            'consent': true
          });
      final result = AssistantResultModel.fromMap(r, local: local);
      if (mounted && _same) setState(() => _result = result);
    } catch (_) {
      if (mounted && _same) {
        setState(() => _error =
            'تعذرت العملية. تحقق من التسجيل والحصة والسياسة وإعداد المزود، ثم أعد المحاولة.');
      }
    } finally {
      if (mounted && _same) {
        try {
          final q = await AssistantCloudClient(_uid!, admin: false).call(
              'academyAssistantQuotaStatus',
              {'institutionId': widget.institutionId});
          if (mounted && _same) {
            setState(() {
              _quota = AssistantQuotaStatusModel.fromMap(q);
              _policy = _quota!.policy;
            });
          }
        } catch (_) {
          if (mounted && _same) {
            setState(() {
              _quota = null;
            });
          }
        }
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('مركز المساعدة التعليمية'),
              actions: [
                IconButton(
                    onPressed: _busy || !_same ? null : _load,
                    icon: const Icon(Icons.refresh),
                    tooltip: 'تحديث السياسة')
              ]),
          body: !_same
              ? const Center(
                  child: Text('تغير الحساب. أغلق الشاشة وأعد فتحها.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                              'البحث المحلي يستخرج مقاطع الدرس المنشور دون مزود خارجي. الإجابة المولدة اختيارية ولا تُستخدم كدرجة أو حضور أو اعتماد رسمي.'))),
                  if (_policy != null) ...[
                    AssistantQuotaCard(status: _quota),
                    RadioGroup<bool>(
                        groupValue: _local,
                        onChanged: (v) {
                          if (v == null ||
                              _busy ||
                              !_same ||
                              _policy == null ||
                              !(v
                                  ? _policy!.localEnabled
                                  : _policy!.externalEnabled)) {
                            return;
                          }
                          setState(() {
                            _local = v;
                            _consent = false;
                            _result = null;
                          });
                        },
                        child: Column(children: [
                          RadioListTile<bool>(
                              value: true,
                              enabled: !_busy && _policy!.localEnabled,
                              title: const Text('بحث في مصادر الدرس'),
                              subtitle: Text(
                                  '${_policy!.localDailyLimit} طلبًا يوميًا للطالب')),
                          RadioListTile<bool>(
                              value: false,
                              enabled: !_busy && _policy!.externalEnabled,
                              title:
                                  const Text('مساعدة مولدة بالذكاء الاصطناعي'),
                              subtitle: Text(
                                  '${_policy!.dailyLimit} طلبًا يوميًا، وفق حصة المؤسسة')),
                        ])),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                              value: 'ask',
                              icon: Icon(Icons.help_outline_rounded),
                              label: Text('سؤال')),
                          ButtonSegment(
                              value: 'summarize',
                              icon: Icon(Icons.short_text_rounded),
                              label: Text('ملخص الدرس')),
                          ButtonSegment(
                              value: 'practice',
                              icon: Icon(Icons.quiz_outlined),
                              label: Text('أسئلة تدريب')),
                        ],
                        selected: {
                          _mode
                        },
                        onSelectionChanged: _busy
                            ? null
                            : (v) => setState(() {
                                  _mode = v.first;
                                  _result = null;
                                  _error = null;
                                })),
                    const SizedBox(height: 10),
                    if (_mode == 'ask')
                      TextField(
                          controller: _question,
                          enabled: !_busy,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: 450,
                          decoration: const InputDecoration(
                              labelText: 'سؤالك عن الدرس'))
                    else
                      Text(
                          _local
                              ? (_mode == 'summarize'
                                  ? 'يعرض أول جملة من كل فقرة منشورة في الدرس مع رمز مصدرها، دون أي توليد.'
                                  : 'يعرض أسئلة مراجعة ثابتة مبنية على عناوين أقسام الدرس، دون أي توليد.')
                              : (_mode == 'summarize'
                                  ? 'يُرسل نص الدرس المنشور (حتى ست فقرات) إلى المزود ليكتب ملخصًا مع الاستشهاد.'
                                  : 'يُرسل نص الدرس المنشور (حتى ست فقرات) إلى المزود ليقترح أسئلة تدريب ذاتي غير محتسبة.'),
                          style: Theme.of(context).textTheme.bodySmall),
                    if (!_local)
                      CheckboxListTile(
                          value: _consent,
                          onChanged: _busy
                              ? null
                              : (v) => setState(() => _consent = v == true),
                          title: const Text(
                              'أوافق على إرسال طلبي ومقاطع الدرس إلى مزود خارجي'),
                          subtitle: const Text(
                              'لا تكتب بيانات شخصية أو أسرارًا في السؤال.')),
                    FilledButton.icon(
                        onPressed: _busy ||
                                (_local
                                    ? !_policy!.localEnabled
                                    : !_policy!.externalEnabled || !_consent)
                            ? null
                            : _ask,
                        icon: Icon(_local
                            ? Icons.search
                            : Icons.auto_awesome_outlined),
                        label: Text(switch ((_mode, _local)) {
                          ('summarize', true) => 'اعرض الملخص الاستخراجي',
                          ('summarize', false) => 'اطلب ملخصًا مع المصادر',
                          ('practice', true) => 'اعرض أسئلة المراجعة',
                          ('practice', false) => 'اطلب أسئلة تدريب',
                          (_, true) => 'ابحث في المصادر',
                          _ => 'اطلب إجابة مع المصادر',
                        })),
                  ],
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (_result != null) AssistantResultPanel(result: _result!),
                ])));
}
