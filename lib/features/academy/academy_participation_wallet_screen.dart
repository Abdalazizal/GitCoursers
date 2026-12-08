import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/security/session_bound_callable.dart';
import 'widgets/academy_wallet_self_audit_panel.dart';
import 'widgets/academy_wallet_verification_panel.dart';
import 'academy_completion_certificate_screen.dart';
import 'academy_recognition_screen.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

/// Private institution-wide formative participation rewards, distinct from marks.
class AcademyParticipationWalletScreen extends StatelessWidget {
  const AcademyParticipationWalletScreen(
      {super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'محفظة إنجازاتي التدريبية',
      builder: (_) =>
          _AcademyParticipationWalletScreenBody(institutionId: institutionId));
}

class _AcademyParticipationWalletScreenBody extends StatefulWidget {
  const _AcademyParticipationWalletScreenBody({required this.institutionId});

  final String institutionId;

  @override
  State<_AcademyParticipationWalletScreenBody> createState() => _WalletState();
}

class _WalletState extends State<_AcademyParticipationWalletScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  Map<String, dynamic>? _summary, _audit;
  final _events = <Map<String, dynamic>>[];
  int? _cursor;
  bool _busy = false, _invalidated = false;
  String? _error;
  bool get _same =>
      !_invalidated &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _subscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != _uid) {
        setState(() {
          _invalidated = true;
          _summary = null;
          _audit = null;
          _events.clear();
          _cursor = null;
        });
      }
    });
    _load(true);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load(bool reset) async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final token = await user.getIdTokenResult();
      if (token.claims?['institutionId'] != widget.institutionId ||
          token.claims?['role'] != 'student' ||
          !user.emailVerified) {
        throw StateError('access');
      }
      await ensureAcademyAppCheck();
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyParticipationWallet')
          .call({
        'institutionId': widget.institutionId,
        'limit': 20,
        if (!reset && _cursor != null) 'beforeRevision': _cursor
      });
      if (!mounted || !_same) return;
      final data = Map<String, dynamic>.from(result.data as Map);
      if (data['scope'] != 'private_formative_wallet_since_v6156') {
        throw StateError('scope');
      }
      for (final key in [
        'points',
        'level',
        'pointsToNext',
        'pointsPerLevel',
        'assignmentCount',
        'quizCount',
        'revision'
      ]) {
        if (data[key] is! int || (data[key] as int) < 0) {
          throw StateError('metrics');
        }
      }
      if ((data['pointsPerLevel'] as int) < 1 ||
          (data['pointsToNext'] as int) < 1 ||
          (data['pointsToNext'] as int) > (data['pointsPerLevel'] as int)) {
        throw StateError('level');
      }
      final rows = (data['events'] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final cursor = data['nextBeforeRevision'] as int?;
      if (!reset && _summary?['revision'] != data['revision']) {
        throw StateError('changed');
      }
      setState(() {
        _summary = data;
        if (reset) {
          _events.clear();
          _audit = null;
        }
        _events.addAll(rows);
        _cursor = cursor;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _error =
            'تعذر تحميل الرصيد. حدّث الصفحة أو تحقق من الصلاحيات والاتصال.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _inspect() async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _error = null;
      _audit = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyParticipationWalletAudit')
          .call({'institutionId': widget.institutionId});
      if (!mounted || !_same) return;
      final data = Map<String, dynamic>.from(result.data as Map);
      if (![
        'complete_receipt_aggregate_max_500',
        'complete_receipt_aggregate_max_2000'
      ].contains(data['scope'])) {
        throw StateError('scope');
      }
      setState(() => _audit = data);
    } catch (_) {
      if (mounted && _same) {
        setState(() => _error =
            'تعذر فحص السجل. الحد الحالي 2000 إيصال، أو قد توجد مشكلة في سلامة السجل.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('محفظة إنجازاتي التدريبية'),
                actions: [
                  IconButton(
                      onPressed: _busy || !_same ? null : () => _load(true),
                      icon: const Icon(Icons.refresh),
                      tooltip: 'تحديث')
                ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'رصيد خاص عبر دورات المؤسسة، يشمل المشاركات الجديدة والمشاركات القديمة التي جرى ترحيلها بعد التحقق من أدلتها عبر شاشة تقدم الدورة ولا يمثل درجة أو شهادة رسمية.'),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (!_same) const Text('تغير الحساب؛ أعد فتح المحفظة.'),
              if (_same) ...[
                AcademyWalletVerificationPanel(
                    institutionId: widget.institutionId),
                AcademyWalletSelfAuditPanel(
                    institutionId: widget.institutionId),
                OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => AcademyRecognitionScreen(
                                    institutionId: widget.institutionId))),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('رتبي وشاراتي ولوحة الشرف')),
                OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    AcademyCompletionCertificateScreen(
                                        institutionId: widget.institutionId))),
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('إفاداتي والتحقق الإلكتروني')),
                OutlinedButton.icon(
                    onPressed: _busy ? null : _inspect,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text(
                        'فحص الرصيد وتوزيع النقاط حسب الدورة (حتى 2000 إيصال)')),
                if (_audit != null)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    _audit!['matches'] == true
                                        ? 'الرصيد يطابق الإيصالات'
                                        : 'يوجد اختلاف؛ راجع مدير المنصة',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                Text(
                                    'الإيصالات المفحوصة: ${_audit!['checkedEvents']}'),
                                Text(
                                    'النقاط حسب الإيصالات: ${(_audit!['computed'] as Map)['points']}'),
                                for (final c in (_audit!['courses'] as List))
                                  ListTile(
                                      dense: true,
                                      title: Text('الدورة: ${c['courseId']}'),
                                      subtitle: Text(
                                          'واجبات: ${c['assignmentCount']} • اختبارات: ${c['quizCount']}'),
                                      trailing: Text('${c['points']} نقطة')),
                              ]))),
              ],
              if (_same && s != null) ...[
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.workspace_premium_outlined,
                                  size: 32),
                              Text('${s['points']} نقطة',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium),
                              Text('المستوى الحالي: ${s['level']}'),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                  value: 1.0 -
                                      (s['pointsToNext'] as int) /
                                          (s['pointsPerLevel'] as int)),
                              Text(
                                  'متبقي ${s['pointsToNext']} نقطة للترقية وفق السياسة الحالية'),
                              Text(s['policySource'] == 'institution'
                                  ? 'سياسة نقاط خاصة بالمؤسسة'
                                  : 'سياسة نقاط المنصة'),
                              Text(
                                  'واجبات: ${s['assignmentCount']} • اختبارات تدريبية: ${s['quizCount']}'),
                            ]))),
                const SizedBox(height: 12),
                Text('سجل منح النقاط',
                    style: Theme.of(context).textTheme.titleLarge),
                if (_events.isEmpty)
                  const HorizonInlineEmpty('لا توجد مشاركات مسجلة حتى الآن.'),
                for (final e in _events)
                  Card(
                      child: ListTile(
                          leading: Icon(e['kind'] == 'assignment'
                              ? Icons.assignment_outlined
                              : Icons.quiz_outlined),
                          title: Text(e['kind'] == 'assignment'
                              ? 'مشاركة في واجب'
                              : 'محاولة اختبار تدريبي'),
                          subtitle: Text(
                              '${e['origin'] == 'verified_backfill' ? 'ترحيل موثق • ' : ''}${e['policySource'] == 'institution' ? 'سياسة المؤسسة • ' : ''}الدورة: ${e['courseId']}\nالنشاط: ${e['activityId']}\n${DateTime.fromMillisecondsSinceEpoch(e['awardedAtMs'] as int).toLocal()}'),
                          trailing: Text('+${e['points']}'))),
                if (_cursor != null)
                  OutlinedButton(
                      onPressed: _busy ? null : () => _load(false),
                      child: const Text('تحميل المزيد من سجل النقاط')),
              ],
            ])));
  }
}
