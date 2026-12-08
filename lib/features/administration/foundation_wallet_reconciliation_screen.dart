import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'foundation_design.dart';

/// Root-only aggregate reconciliation. Never edits the underlying receipts.
class FoundationWalletReconciliationScreen extends StatelessWidget {
  const FoundationWalletReconciliationScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تدقيق محافظ الإنجازات',
      builder: (_) => _FoundationWalletReconciliationScreenBody());
}

class _FoundationWalletReconciliationScreenBody extends StatefulWidget {
  const _FoundationWalletReconciliationScreenBody();

  @override
  State<_FoundationWalletReconciliationScreenBody> createState() =>
      _ReconciliationState();
}

class _ReconciliationState
    extends State<_FoundationWalletReconciliationScreenBody> {
  final _institution = TextEditingController(),
      _student = TextEditingController(),
      _reason = TextEditingController();
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  bool _busy = false, _invalid = false;
  String? _message;
  Map<String, dynamic>? _report;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _subscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _report = null;
          _institution.clear();
          _student.clear();
          _reason.clear();
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _institution.dispose();
    _student.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(bool repair) async {
    if (_busy || !_same) return;
    final inst = _institution.text.trim(),
        student = _student.text.trim(),
        reason = _reason.text.trim(),
        digest = _report?['previewDigest'];
    if (inst.isEmpty ||
        student.isEmpty ||
        (repair && (reason.length < 5 || digest is! String))) {
      setState(() => _message =
          'أدخل معرف المؤسسة والطالب وسبب التصحيح (5 أحرف على الأقل).');
      return;
    }
    if (repair) {
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد تسوية الرصيد'),
                  content: const Text(
                      'سيتم تصحيح العدادات فقط لتطابق الإيصالات الموجودة. لن تُنشأ أو تُحذف أي مشاركة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد التصحيح'))
                  ]));
      if (ok != true || !mounted || !_same) return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _report = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable(repair
              ? 'foundationRepairWalletAggregate'
              : 'foundationPreviewWalletReconciliation')
          .call({
        'institutionId': inst,
        'studentUid': student,
        if (repair) 'previewDigest': digest,
        if (repair) 'reason': reason
      });
      if (!mounted || !_same) return;
      final data = Map<String, dynamic>.from(r.data as Map);
      if (![
        'complete_receipt_aggregate_max_500',
        'complete_receipt_aggregate_max_2000'
      ].contains(data['scope'])) {
        throw StateError('scope');
      }
      setState(() {
        if (repair) {
          _message = data['repaired'] == true
              ? 'تمت التسوية وتسجيلها. أعد الفحص للتحقق.'
              : 'لا يوجد اختلاف يحتاج إلى تسوية.';
        } else {
          _report = data;
        }
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر التنفيذ. تحقق من الصلاحيات وسلامة الإيصالات وحد 2000 إيصال، وأعد المعاينة إذا تغير الرصيد.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('تدقيق محافظ الإنجازات')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'مطابقة كامل سجل الإيصالات حتى 2000 إيصال. لا يمكن إنشاء نقاط أو تغيير الإيصالات أو الدرجات الرسمية بهذه الأداة.'),
            if (!_same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _institution,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'معرف المؤسسة'),
                  onChanged: (_) => setState(() => _report = null)),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _student,
                  enabled: !_busy,
                  decoration:
                      const InputDecoration(labelText: 'معرف الطالب UID'),
                  onChanged: (_) => setState(() => _report = null)),
              const SizedBox(height: 12),
              FilledButton.icon(
                  onPressed: _busy ? null : () => _run(false),
                  icon: const Icon(Icons.search),
                  label: const Text('معاينة المطابقة')),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              if (_report != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  _report!['matches'] == true
                                      ? 'الرصيد مطابق'
                                      : 'اختلاف في العدادات',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              Text(
                                  'عدد الإيصالات: ${_report!['checkedEvents']}'),
                              for (final entry in const {
                                'points': 'النقاط',
                                'assignmentCount': 'الواجبات',
                                'quizCount': 'الاختبارات'
                              }.entries)
                                ListTile(
                                    title: Text(entry.value),
                                    subtitle: Text(
                                        'المحفوظ: ${(_report!['stored'] as Map)[entry.key]} • المحسوب: ${(_report!['computed'] as Map)[entry.key]}')),
                              if (_report!['matches'] != true) ...[
                                TextField(
                                    controller: _reason,
                                    enabled: !_busy,
                                    maxLength: 500,
                                    decoration: const InputDecoration(
                                        labelText: 'سبب التسوية (إلزامي)')),
                                FilledButton(
                                    onPressed: _busy ? null : () => _run(true),
                                    child: const Text(
                                        'تصحيح العدادات بعد المعاينة'))
                              ],
                            ]))),
            ],
          ])));
}
