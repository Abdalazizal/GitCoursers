import '../../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../core/security/academy_firebase.dart';

/// Optional, manually advanced audit. The server enforces the quota, policy,
/// scope and expected digest. This client never repairs a balance.
class AcademyWalletSelfAuditPanel extends StatefulWidget {
  const AcademyWalletSelfAuditPanel({super.key, required this.institutionId});
  final String institutionId;
  @override
  State<AcademyWalletSelfAuditPanel> createState() => _SelfAuditPanelState();
}

class _SelfAuditPanelState extends State<AcademyWalletSelfAuditPanel> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  Map<String, dynamic>? _state;
  String? _message;
  bool _busy = false, _invalid = false;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _subscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != _uid) {
        setState(() {
          _invalid = true;
          _state = null;
          _message = null;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant AcademyWalletSelfAuditPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.institutionId != widget.institutionId) {
      _invalid = true;
      _state = null;
      _message = null;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _call(String action) async {
    if (_busy || !_same) return;
    final inst = widget.institutionId, job = _state?['job'];
    if (action == 'step' &&
        (job is! Map ||
            job['expectedDigest'] is! String ||
            job['studentControlled'] != true)) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyWalletSelfAudit',
              options:
                  HttpsCallableOptions(timeout: const Duration(seconds: 120)))
          .call({
        'institutionId': inst,
        'action': action,
        if (action == 'step') 'expectedDigest': (job as Map)['expectedDigest']
      });
      if (!mounted || !_same || inst != widget.institutionId) return;
      final data = Map<String, dynamic>.from(r.data as Map);
      if (data['scope'] != 'private_wallet_self_audit' ||
          data['policy'] is! Map ||
          data['revision'] is! int ||
          data['status'] is! String) {
        throw StateError('scope');
      }
      final policy = data['policy'] as Map;
      if (policy['enabled'] is! bool || policy['maxEvents'] is! int) {
        throw StateError('policy');
      }
      final next = data['job'];
      if (next != null &&
          (next is! Map ||
              next['processed'] is! int ||
              next['total'] is! int ||
              next['studentControlled'] is! bool)) {
        throw StateError('job');
      }
      setState(() => _state = data);
    } on FirebaseFunctionsException catch (e) {
      if (mounted && _same) {
        setState(() => _message = switch (e.message) {
              'invalid_wallet_self_audit_throttle' =>
                'انتظر ثانيتين على الأقل بين الدفعات.',
              'invalid_wallet_self_audit_daily_limit' =>
                'استُخدمت حصة بدء التدقيق لهذا اليوم.',
              'invalid_wallet_self_audit_disabled' =>
                'المؤسسة لا تسمح بالتدقيق الذاتي.',
              'invalid_wallet_self_audit_active_job' =>
                'توجد مهمة أخرى نشطة؛ راجع الإدارة.',
              'invalid_wallet_self_audit_needs_repair' =>
                'توجد فروق تستدعي تسوية الإدارة.',
              'invalid_wallet_self_audit_authorization' =>
                'تغيرت السياسة أو انتقلت المهمة للإدارة؛ حدّث الحالة.',
              'invalid_wallet_job_conflict' =>
                'تغيرت المهمة؛ حدّث الحالة قبل المتابعة.',
              _ => 'تعذر الإجراء؛ تحقق من السياسة والرصيد والاتصال.'
            });
      }
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message = 'تعذر تحميل التدقيق الذاتي.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('بدء التدقيق الذاتي'),
                content: const Text(
                    'تُفحص محفظتك على دفعات محفوظة. قد يستغرق الفحص عدة خطوات. لا تُعدّل الأرصدة ولا تُمنح الجوائز تلقائيًا. يُسمح بجولة جديدة واحدة يوميًا وفق توقيت UTC.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('بدء'))
                ]));
    if (yes == true && mounted && _same) await _call('start');
  }

  @override
  Widget build(BuildContext context) {
    final policy = _state?['policy'] as Map?, job = _state?['job'] as Map?;
    final enabled = policy?['enabled'] == true,
        revision = _state?['revision'] as int?;
    final total = job?['total'] as int? ?? 0,
        processed = job?['processed'] as int? ?? 0;
    final active = job?['status'] == 'running',
        controlled = job?['studentControlled'] == true;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('التدقيق الذاتي للمحافظ الكبيرة',
                  style: Theme.of(context).textTheme.titleMedium),
              const Text(
                  'خيار مؤسسي اختياري. يُحفظ تقدم التدقيق على الخادم، وتُستكمل الدفعات يدويًا. لا يتيح تصحيح الأرصدة.'),
              OutlinedButton.icon(
                  onPressed: _busy || !_same ? null : () => _call('get'),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحميل الحالة والسياسة')),
              if (_busy) const LinearProgressIndicator(),
              if (_same && _message != null) Text(_message!),
              if (_same && policy != null) ...[
                Text(enabled
                    ? 'مسموح حتى ${policy['maxEvents']} إيصال'
                    : 'التدقيق الذاتي غير مفعّل في مؤسستك'),
                if (job != null) ...[
                  Text('تم فحص $processed من $total إيصال'),
                  LinearProgressIndicator(
                      value: total > 0
                          ? (processed / total).clamp(0.0, 1.0).toDouble()
                          : 0),
                  if (job['matches'] == false)
                    const Text('العدادات لا تطابق الإيصالات؛ راجع الإدارة.'),
                  if (active && !controlled)
                    const Text(
                        'المهمة ليست تحت التحكم الذاتي أو تغيرت السياسة.')
                ],
                if (enabled &&
                    revision != null &&
                    revision > 2000 &&
                    revision <= (policy['maxEvents'] as int)) ...[
                  if (!active && _state?['status'] != 'verified')
                    FilledButton(
                        onPressed: _busy ? null : _start,
                        child: const Text('بدء جولة تدقيق ذاتي')),
                  if (active && controlled)
                    FilledButton.icon(
                        onPressed: _busy ? null : () => _call('step'),
                        icon: const Icon(Icons.navigate_next),
                        label: const Text('تدقيق الدفعة التالية (200 إيصال)')),
                ],
                if (_state?['status'] == 'verified')
                  const Text(
                      'الفحص مطابق لحظة الاستعلام؛ تُراجع الصلاحية عند كل عملية منح.'),
              ],
            ])));
  }
}
