import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'foundation_award_approval_screen.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'foundation_design.dart';

/// Root-only certificate sharing policy and permanent award revocation.
class FoundationRecognitionSecurityScreen extends StatelessWidget {
  const FoundationRecognitionSecurityScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حوكمة الإفادات والجوائز',
      builder: (_) => _FoundationRecognitionSecurityScreenBody());
}

class _FoundationRecognitionSecurityScreenBody extends StatefulWidget {
  const _FoundationRecognitionSecurityScreenBody();

  @override
  State<_FoundationRecognitionSecurityScreenBody> createState() =>
      _SecurityState();
}

class _SecurityState extends State<_FoundationRecognitionSecurityScreenBody> {
  final _institution = TextEditingController(),
      _student = TextEditingController(),
      _limit = TextEditingController(),
      _hours = TextEditingController(),
      _reason = TextEditingController(),
      _historyRevision = TextEditingController();
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  bool _invalid = false, _busy = false, _enabled = true;
  int? _revision;
  Map<String, dynamic>? _control;
  String? _message, _cursor;
  final _awards = <Map<String, dynamic>>[];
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
          _clear();
          _institution.clear();
          _student.clear();
        });
      }
    });
  }

  void _clear() {
    _control = null;
    _revision = null;
    _awards.clear();
    _cursor = null;
    _reason.clear();
    _limit.clear();
    _hours.clear();
    _historyRevision.clear();
    _message = null;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    for (final c in [
      _institution,
      _student,
      _limit,
      _hours,
      _reason,
      _historyRevision
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    await ensureAcademyAppCheck();
    if (!_same) throw StateError('account');
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(data);
    if (!_same) throw StateError('account');
    return Map<String, dynamic>.from(r.data as Map);
  }

  void _apply(Map p, {bool history = false}) {
    if (!history) _revision = p['revision'] as int;
    _enabled = p['enabled'] == true;
    _limit.text = '${p['dailyLimit']}';
    _hours.text = '${p['maxHours']}';
  }

  Future<void> _policy(String action) async {
    if (_busy || !_same) return;
    final id = _institution.text.trim(),
        limit = int.tryParse(_limit.text),
        hours = int.tryParse(_hours.text),
        rev = int.tryParse(_historyRevision.text);
    if (id.isEmpty ||
        (action == 'save' &&
            (_revision == null ||
                limit == null ||
                limit < 1 ||
                limit > 100 ||
                hours == null ||
                hours < 1 ||
                hours > 168 ||
                _reason.text.trim().length < 12)) ||
        (action == 'history' &&
            (_revision == null || rev == null || rev < 1))) {
      setState(() => _message =
          'تحقق من المعرف والمراجعة والحدود والسبب (12 حرفًا على الأقل).');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final r = await _call(
          action == 'save'
              ? 'foundationSaveCertificateSharePolicy'
              : action == 'history'
                  ? 'foundationCertificateSharePolicyHistory'
                  : 'foundationGetCertificateSharePolicy',
          {
            'institutionId': id,
            if (action == 'save')
              'policy': {
                'revision': _revision,
                'enabled': _enabled,
                'dailyLimit': limit,
                'maxHours': hours
              },
            if (action == 'save') 'reason': _reason.text.trim(),
            if (action == 'history') 'revision': rev
          });
      if (!mounted || !_same) return;
      setState(() {
        _apply(r['policy'] as Map, history: action == 'history');
        _message = action == 'history'
            ? 'تم تحميل القيم القديمة للمعاينة؛ الحفظ ينشئ مراجعة جديدة. السبب السابق: ${r['reason']}'
            : action == 'save'
                ? 'حُفظت السياسة وسجل المراجعة.'
                : 'تم تحميل السياسة.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر تنفيذ السياسة؛ أعد تحميلها وتحقق من الصلاحيات والبيانات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _list({bool more = false}) async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _message = null;
      if (!more) {
        _awards.clear();
        _cursor = null;
      }
    });
    try {
      final r = await _call('foundationListPermanentBadges', {
        'institutionId': _institution.text.trim(),
        'studentUid': _student.text.trim(),
        'cursor': more ? _cursor : null
      });
      if (!mounted || !_same) return;
      setState(() {
        _awards.addAll((r['items'] as List)
            .map((x) => Map<String, dynamic>.from(x as Map)));
        _cursor = r['nextCursor'] as String?;
        _message = 'تم تحميل سجل الجوائز.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(
            () => _message = 'تعذر تحميل السجل؛ تحقق من المعرفات والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grantControl(bool revoke) async {
    if (_busy || !_same) return;
    final institution = _institution.text.trim(),
        student = _student.text.trim(),
        epoch = _control?['epoch'];
    String reason = '';
    if (revoke) {
      if (epoch is! int) return;
      final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('إبطال رموز الطالب السابقة'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'لا تُلغى الإفادات ولا تُصفّر الحصة اليومية. يمكن إصدار رموز جديدة وفق السياسة.'),
                    TextField(
                        maxLength: 500,
                        onChanged: (v) => reason = v,
                        decoration: const InputDecoration(
                            labelText: 'سبب الإبطال (12 حرفًا على الأقل)'))
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إبطال الرموز'))
                  ]));
      if (confirm != true || !mounted || !_same) return;
      if (reason.trim().length < 12) {
        setState(() => _message = 'سبب الإبطال إلزامي.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _control = null;
      _message = null;
    });
    try {
      final r = await _call(
          revoke
              ? 'foundationRevokeStudentCertificateGrants'
              : 'foundationInspectCertificateGrantControl',
          {
            'institutionId': institution,
            'studentUid': student,
            if (revoke) 'expectedEpoch': epoch,
            if (revoke) 'reason': reason.trim()
          });
      if (!mounted || !_same) return;
      setState(() {
        if (revoke) {
          _message = 'أُبطلت الرموز السابقة؛ أعد المعاينة.';
        } else {
          _control = r;
        }
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر تنفيذ إجراء الرموز؛ أعد المعاينة وتحقق من المعرفات والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(Map<String, dynamic> row) async {
    if (_busy || !_same) return;
    final institution = _institution.text.trim(),
        student = _student.text.trim();
    String reason = '';
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('طلب إلغاء الجائزة'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      '${(row['badge'] as Map)['name']} — سيبقى سجل المنح محفوظًا؛ لا ينفذ الإلغاء إلا بعد اعتماد مدير آخر.'),
                  TextField(
                      maxLength: 500,
                      onChanged: (v) => reason = v,
                      decoration: const InputDecoration(
                          labelText: 'سبب الإلغاء (12 حرفًا على الأقل)'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إرسال الطلب'))
                ]));
    if (confirm != true || !mounted || !_same) return;
    if (reason.trim().length < 12) {
      setState(() => _message = 'السبب إلزامي (12 حرفًا على الأقل).');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await _call('foundationRequestBadgeRevocation', {
        'institutionId': institution,
        'studentUid': student,
        'awardId': row['awardId'],
        'awardDigest': row['awardDigest'],
        'reason': reason.trim()
      });
      if (!mounted || !_same) return;
      setState(() {
        _message = r['existing'] == true
            ? 'طلب قيد الموافقة موجود مسبقًا.'
            : 'سُجل طلب الإلغاء؛ يحتاج موافقة مستقلة.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message = 'تعذر الإلغاء؛ أعد تحميل سجل الطالب.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('حوكمة الإفادات والجوائز')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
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
                  onChanged: (_) => setState(_clear)),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              const SizedBox(height: 12),
              Text('سياسة رموز التحقق',
                  style: Theme.of(context).textTheme.titleLarge),
              OutlinedButton(
                  onPressed: _busy ? null : () => _policy('load'),
                  child: const Text('تحميل السياسة الحالية')),
              if (_revision != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('المراجعة الحالية: $_revision'),
                              SwitchListTile(
                                  value: _enabled,
                                  onChanged: _busy
                                      ? null
                                      : (v) => setState(() => _enabled = v),
                                  title: const Text('إتاحة إصدار رموز جديدة'),
                                  subtitle: const Text(
                                      'الرموز الصادرة سابقًا تحتفظ بصلاحيتها ما لم تُبطل.')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _limit,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: 'الحصة اليومية (1–100)')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _hours,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'المدة القصوى بالساعات (1–168)')),
                              TextField(
                                  controller: _reason,
                                  enabled: !_busy,
                                  maxLength: 500,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'سبب الحفظ (12 حرفًا على الأقل)')),
                              FilledButton(
                                  onPressed:
                                      _busy ? null : () => _policy('save'),
                                  child:
                                      const Text('حفظ السياسة كمراجعة جديدة')),
                              const Divider(),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _historyRevision,
                                  enabled: !_busy,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: 'رقم المراجعة السابقة')),
                              OutlinedButton(
                                  onPressed:
                                      _busy ? null : () => _policy('history'),
                                  child: const Text('معاينة قيم مراجعة سابقة')),
                            ]))),
              OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => FoundationAwardApprovalScreen(
                                  initialInstitution:
                                      _institution.text.trim()))),
                  child: const Text('إدارة طلبات الإلغاء والموافقات')),
              const Divider(),
              Text('سجل الجوائز الدائمة',
                  style: Theme.of(context).textTheme.titleLarge),
              const Text(
                  'الإلغاء لا يغير نقاط الخبرة أو الدرجات الرسمية. يتطلب طلبًا موثقًا وموافقة مدير منصة آخر.'),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _student,
                  enabled: !_busy,
                  decoration:
                      const InputDecoration(labelText: 'معرف الطالب UID'),
                  onChanged: (_) => setState(() {
                        _awards.clear();
                        _cursor = null;
                        _control = null;
                      })),
              OutlinedButton(
                  onPressed: _busy ? null : () => _grantControl(false),
                  child: const Text('معاينة حالة رموز الطالب')),
              if (_control != null) ...[
                Text(
                    'جيل الرموز: ${_control!['epoch']} • الصادر اليوم: ${_control!['issuedToday']} / ${_control!['dailyLimit']}'),
                OutlinedButton(
                    onPressed: _busy ? null : () => _grantControl(true),
                    child: const Text('إبطال جميع الرموز السابقة لهذا الطالب'))
              ],
              OutlinedButton(
                  onPressed: _busy ? null : () => _list(),
                  child: const Text('عرض الجوائز')),
              for (final row in _awards)
                Card(
                    child: ListTile(
                        title: Text('${(row['badge'] as Map)['name']}'),
                        subtitle: Text(row['status'] == 'revoked'
                            ? 'ملغاة: ${row['reason']}'
                            : 'سارية • مراجعة ${row['catalogRevision']}'),
                        trailing: row['status'] == 'active'
                            ? TextButton(
                                onPressed: _busy ? null : () => _revoke(row),
                                child: const Text('طلب إلغاء'))
                            : null)),
              if (_cursor != null)
                OutlinedButton(
                    onPressed: _busy ? null : () => _list(more: true),
                    child: const Text('مزيد من الجوائز')),
            ]
          ])));
}
