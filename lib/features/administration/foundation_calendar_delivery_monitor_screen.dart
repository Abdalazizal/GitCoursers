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
import '../academy/widgets/academy_program_visual_identity.dart';

class FoundationCalendarDeliveryMonitorScreen extends StatelessWidget {
  const FoundationCalendarDeliveryMonitorScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مراقبة تنبيهات التقويم',
      builder: (_) => _FoundationCalendarDeliveryMonitorScreenBody());
}

class _FoundationCalendarDeliveryMonitorScreenBody extends StatefulWidget {
  const _FoundationCalendarDeliveryMonitorScreenBody();

  @override
  State<_FoundationCalendarDeliveryMonitorScreenBody> createState() =>
      _MonitorState();
}

class _MonitorState
    extends State<_FoundationCalendarDeliveryMonitorScreenBody> {
  final _institution = TextEditingController();
  String? _uid, _error;
  Map<String, dynamic>? _data;
  bool _busy = false, _invalid = false;
  StreamSubscription<User?>? _auth;
  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid;
    _invalid = _uid == null;
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _data = null;
          _error = null;
          _institution.clear();
        });
      }
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    _institution.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final inst = _institution.text.trim();
    if (_busy || _invalid || !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(inst)) {
      return;
    }
    setState(() {
      _busy = true;
      _data = null;
      _error = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (_invalid || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      final res = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('foundationCalendarDeliveryMonitor')
          .call({'institutionId': inst});
      final data = Map<String, dynamic>.from(res.data as Map);
      if (data['scope'] != 'institution_calendar_delivery_record_counts' ||
          data['institutionId'] != inst ||
          data['states'] is! Map ||
          data['consistent'] is! bool ||
          ['total', 'unclassified', 'due', 'expiredLease', 'internalNotices']
              .any((k) => data[k] is! int || (data[k] as int) < 0)) {
        throw const FormatException('invalid report');
      }
      if (mounted &&
          !_invalid &&
          _institution.text.trim() == inst &&
          FirebaseAuth.instance.currentUser?.uid == _uid) {
        setState(() => _data = data);
      }
    } catch (_) {
      if (mounted && !_invalid) {
        setState(() => _error = 'تعذر جلب مؤشرات الإرسال.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const labels = {
    'queued': 'في الطابور',
    'sending': 'قيد الإرسال',
    'sent': 'أرسل إلى جهاز واحد على الأقل',
    'failed': 'فشل نهائي',
    'skipped_owner_mismatch': 'عدم تطابق المالك',
    'skipped_account_untrusted': 'حساب غير مؤهل',
    'skipped_access_revoked': 'سحب الوصول',
    'skipped_stale': 'موعد متقادم',
    'skipped_policy_disabled': 'تعطيل السياسة',
    'skipped_no_device': 'لا جهاز مسجل'
  };
  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
          child: Scaffold(
              appBar:
                  AcademyAppBar(title: const Text('مراقبة تنبيهات التقويم')),
              body: _invalid
                  ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
                  : DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: AcademyProgramVisualIdentity.backgroundFor(
                              Theme.of(context))),
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(children: [
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: _institution,
                                          enabled: !_busy,
                                          decoration: const InputDecoration(
                                              labelText: 'معرف المؤسسة'),
                                          onChanged: (_) =>
                                              setState(() => _data = null)),
                                      const SizedBox(height: 10),
                                      FilledButton.icon(
                                          onPressed: _busy ? null : _load,
                                          icon: const Icon(
                                              Icons.analytics_outlined),
                                          label: const Text('عرض المؤشرات'))
                                    ]))),
                            if (_busy) const LinearProgressIndicator(),
                            if (_error != null) Text(_error!),
                            if (_data != null) ...[
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                'مؤشرات السجلات للمؤسسة ${_data!['institutionId']}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge),
                                            const Text(
                                                'العدادات ليست لقطة ذرية أو دليل وصول للهاتف.'),
                                            if (_data!['consistent'] != true)
                                              const Text(
                                                  'تغيرت البيانات أثناء الاستعلام؛ أعد التحميل.'),
                                            for (final e in {
                                              'total': 'إجمالي مهام الإرسال',
                                              'due': 'مستحقة في الطابور',
                                              'expiredLease': 'حجوزات متقادمة',
                                              'internalNotices':
                                                  'تذكيرات داخلية محفوظة',
                                              'unclassified': 'حالات غير مصنفة'
                                            }.entries)
                                              ListTile(
                                                  title: Text(e.value),
                                                  trailing:
                                                      Text('${_data![e.key]}'))
                                          ]))),
                              for (final e in labels.entries)
                                Card(
                                    child: ListTile(
                                        title: Text(e.value),
                                        trailing: Text(
                                            '${(_data!['states'] as Map)[e.key] ?? "—"}'))),
                            ]
                          ])))));
}
