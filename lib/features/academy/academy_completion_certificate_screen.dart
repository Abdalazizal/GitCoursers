import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import '../../core/academy/academy_signed_certificate_payload.dart';
import 'widgets/academy_certificate_grant_qr.dart';
import '../../core/academy/academy_certificate_grant_payload.dart';
import 'package:printing/printing.dart';
import '../../core/academy/academy_certificate_print.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

/// Internal completion statements based on the existing independently approved record.
class AcademyCompletionCertificateScreen extends StatelessWidget {
  const AcademyCompletionCertificateScreen(
      {super.key,
      this.institutionId,
      this.courseId,
      this.cohortId,
      this.rootAdmin = false,
      this.verificationOnly = false});

  final String? institutionId, courseId, cohortId;
  final bool rootAdmin, verificationOnly;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: rootAdmin ? 'سجل إفادات الإكمال' : 'إفادات إكمال الدورات',
      builder: (_) => _AcademyCompletionCertificateScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          cohortId: cohortId,
          rootAdmin: rootAdmin,
          verificationOnly: verificationOnly));
}

class _AcademyCompletionCertificateScreenBody extends StatefulWidget {
  const _AcademyCompletionCertificateScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.cohortId,
      required this.rootAdmin,
      required this.verificationOnly});

  final String? institutionId, courseId, cohortId;
  final bool rootAdmin, verificationOnly;

  @override
  State<_AcademyCompletionCertificateScreenBody> createState() =>
      _CertificateState();
}

class _CertificateState extends State<_AcademyCompletionCertificateScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  late final _institution = TextEditingController(text: widget.institutionId);
  final _code = TextEditingController(),
      _claimant = TextEditingController(),
      _reason = TextEditingController();
  StreamSubscription<User?>? _subscription;
  final _items = <Map<String, dynamic>>[];
  final _grants = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _history = [];
  final _grantToken = TextEditingController();
  String? _grantCursor;
  int? _remainingToday;
  int _dailyLimit = 10;
  int _maxHours = 168;
  bool _issuanceEnabled = true;
  String _registryStatus = 'all';
  bool _useGrant = true;
  Map<String, dynamic>? _result;
  String? _cursor, _message;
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
          _items.clear();
          _grants.clear();
          _remainingToday = null;
          _history.clear();
          _grantToken.clear();
          _result = null;
          _cursor = null;
          _code.clear();
          _claimant.clear();
          _reason.clear();
        });
      }
    });
    if (!widget.rootAdmin && !widget.verificationOnly) _run('list');
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _institution.dispose();
    _code.dispose();
    _claimant.dispose();
    _reason.dispose();
    _grantToken.dispose();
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
    final output = Map<String, dynamic>.from(r.data as Map);
    if (!name.startsWith('foundation') &&
        name != 'academyIssueCompletionCertificate' &&
        ![
          'internal_completion_certificate_not_accreditation',
          'private_certificate_verification_grant'
        ].contains(output['scope'])) {
      throw StateError('scope');
    }
    return output;
  }

  Future<void> _run(String action) async {
    if (_busy || !_same) return;
    final institution = _institution.text.trim();
    setState(() {
      _busy = true;
      _message = null;
      _result = null;
      _history = [];
    });
    try {
      if (action == 'issue') {
        final r = await _call('academyIssueCompletionCertificate', {
          'institutionId': institution,
          'courseId': widget.courseId,
          'cohortId': widget.cohortId
        });
        if (!mounted || !_same) return;
        setState(() {
          _result = Map<String, dynamic>.from(r['certificate'] as Map);
          _message = r['existing'] == true
              ? 'الإفادة موجودة لهذا الاعتماد.'
              : 'صدرت إفادة الإكمال الداخلية.';
        });
      } else if (action == 'registry' || action == 'registryMore') {
        final r = await _call('foundationCertificateRegistry', {
          'institutionId': institution,
          'status': _registryStatus == 'all' ? null : _registryStatus,
          'cursor': action == 'registryMore' ? _cursor : null
        });
        if (!mounted || !_same) return;
        setState(() {
          if (action == 'registry') _items.clear();
          _items.addAll((r['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map)));
          _cursor = r['nextCursor'] as String?;
        });
      } else if (action == 'cleanup') {
        final r = await _call('foundationCleanupCertificateGrants',
            {'institutionId': institution});
        if (!mounted || !_same) return;
        setState(() => _message =
            'حُذف ${r['deleted']} رمزًا منتهيًا؛ تعذر ${r['failed']}؛ ${r['mayHaveMore'] == true ? 'قد توجد دفعة أخرى.' : ''}');
      } else if (action == 'history') {
        final r = await _call('foundationCertificateHistory',
            {'institutionId': institution, 'code': _code.text.trim()});
        if (!mounted || !_same) return;
        setState(() {
          _result = Map<String, dynamic>.from(r['certificate'] as Map);
          _history = (r['entries'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      } else if (action == 'grants' || action == 'grantsMore') {
        final r = await _call('academyListCertificateGrants', {
          'institutionId': institution,
          'cursor': action == 'grantsMore' ? _grantCursor : null
        });
        if (!mounted || !_same) return;
        setState(() {
          if (action == 'grants') _grants.clear();
          _grants.addAll((r['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map)));
          _grantCursor = r['nextCursor'] as String?;
          _remainingToday = r['remainingToday'] as int?;
          _dailyLimit = r['dailyLimit'] as int? ?? 10;
          _maxHours = r['maxHours'] as int? ?? 168;
          _issuanceEnabled = r['issuanceEnabled'] != false;
        });
      } else if (action == 'verify') {
        final r = _useGrant
            ? (_grantToken.text
                    .trim()
                    .startsWith(AcademySignedCertificatePayload.prefix)
                ? await _call(
                    'academyVerifySignedCertificateGrant',
                    AcademySignedCertificatePayload.parse(
                        _grantToken.text, institution))
                : await _call('academyVerifyCertificateGrant', {
                    'institutionId': institution,
                    'token': AcademyCertificateGrantPayload.parse(
                        _grantToken.text, institution)
                  }))
            : await _call('academyVerifyCompletionCertificate', {
                'institutionId': institution,
                'code': _code.text.trim(),
                'claimantUid': _claimant.text.trim()
              });
        if (!mounted || !_same) return;
        setState(() {
          _result = r['certificate'] is Map
              ? Map<String, dynamic>.from(r['certificate'] as Map)
              : null;
          _message = switch (r['status']) {
            'verified' => _useGrant
                ? (r['signatureVerified'] == true
                    ? 'التوقيع التقني مطابق ورمز المشاركة ساري؛ لا يثبت هوية حامل الرمز.'
                    : 'رمز المشاركة صالح واعتماد الإكمال ساري؛ لا يثبت هوية حامل الرمز.')
                : 'الإفادة مطابقة للمعرف المدخل واعتماد الإكمال ساري.',
            'revoked' => 'أُلغيت الإفادة.',
            'stale' => 'الاعتماد أو المحتوى لم يعد مطابقًا.',
            'not_verified' => 'لم تتحقق المطابقة.',
            _ => 'نتيجة غير معروفة.'
          };
        });
      } else if (action == 'inspect') {
        final r = await _call('foundationInspectCompletionCertificate',
            {'institutionId': institution, 'code': _code.text.trim()});
        if (!mounted || !_same) return;
        setState(
            () => _result = Map<String, dynamic>.from(r['certificate'] as Map));
      } else if (action == 'revoke') {
        final r = await _call('foundationRevokeCompletionCertificate', {
          'institutionId': institution,
          'code': _code.text.trim(),
          'expectedRevision': 1,
          'reason': _reason.text.trim()
        });
        if (!mounted || !_same) return;
        setState(() {
          _result = Map<String, dynamic>.from(r['certificate'] as Map);
          _message = 'أُلغيت الإفادة وسُجل السبب في التدقيق.';
          _items.removeWhere((e) => e['code'] == _code.text.trim());
          _cursor = null;
        });
      } else {
        final r = await _call('academyListCompletionCertificates', {
          'institutionId': institution,
          'cursor': action == 'more' ? _cursor : null
        });
        if (!mounted || !_same) return;
        final rows = (r['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        setState(() {
          if (action != 'more') _items.clear();
          _items.addAll(rows);
          _cursor = r['nextCursor'] as String?;
        });
      }
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر التنفيذ. تحقق من الصلاحيات والاتصال وصحة اعتماد الدورة والرمز.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRevocation() async {
    if (_result?['code'] != _code.text.trim() ||
        _result?['status'] != 'active') {
      return;
    }
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إلغاء الإفادة نهائيًا'),
                content: const Text(
                    'لن يمكن إعادة إصدار الإفادة لنفس مراجعة الاعتماد. تأكد من الرمز والسبب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد الإلغاء'))
                ]));
    if (yes == true && mounted && _same) await _run('revoke');
  }

  Future<void> _shareGrant(Map<String, dynamic> row,
      {bool signed = false}) async {
    if (_busy || !_same) return;
    setState(() => _busy = true);
    try {
      final r = await _call('academyGetCertificateSharePolicy',
          {'institutionId': _institution.text.trim()});
      if (!mounted || !_same) return;
      final p = r['policy'] as Map;
      setState(() {
        _maxHours = p['maxHours'] as int;
        _issuanceEnabled = p['enabled'] == true && r['emergencyFrozen'] != true;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message = 'تعذر تحميل سياسة المشاركة.');
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!_issuanceEnabled) {
      setState(() => _message = 'إصدار الرموز الجديدة معطل حسب سياسة المؤسسة.');
      return;
    }
    final hours = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: const Text('صلاحية رمز المشاركة المؤقت'),
                children: [
                  for (final h in <int>{1, 24, 72, 168, _maxHours}
                      .where((h) => h <= _maxHours))
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, h),
                        child: Text('$h ساعة'))
                ]));
    if (hours == null || !mounted || !_same) return;
    setState(() => _busy = true);
    try {
      final r = await _call(
          signed
              ? 'academyCreateSignedCertificateGrant'
              : 'academyCreateCertificateGrant',
          {
            'institutionId': _institution.text.trim(),
            'code': row['code'],
            'validHours': hours
          });
      if (!mounted || !_same) return;
      final token = r['token'] as String;
      final institution = _institution.text.trim();
      final payload = AcademyCertificateGrantPayload.encode(institution, token);
      final signedPayload = signed
          ? AcademySignedCertificatePayload.encode(
              institution, token, r['signedPacket'] as Map)
          : null;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('رمز تحقق خاص مؤقت'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'لا يلزم مشاركة معرف حسابك. يستطيع أي عضو موثق في المؤسسة يحمل هذا الرمز التحقق قبل انتهاء صلاحيته؛ لا يمكن استرجاع الرمز من الخادم.'),
                    StreamBuilder<User?>(
                        stream: FirebaseAuth.instance.authStateChanges(),
                        builder: (context, snapshot) => _same
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                AcademyCertificateGrantQr(
                                    institutionId: institution, token: token),
                                const Text(
                                    'أي شخص يلتقط الرمز قد يستخدمه إذا كان عضوًا موثقًا في المؤسسة. لا تشاركه إلا مع المقصود.'),
                                if (signed)
                                  const Text(
                                      'رمز QR يمثل رمز المشاركة العادي؛ انسخ الحزمة الموقعة للتحقق من التوقيع.'),
                                SelectableText(token)
                              ])
                            : const Text('تغير الحساب')),
                    Text(
                        'ينتهي: ${DateTime.fromMillisecondsSinceEpoch(r['expiresAtMs'] as int).toLocal()}')
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () async {
                          if (!_same) return;
                          await Clipboard.setData(ClipboardData(text: token));
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('نسخ الرمز')),
                    TextButton(
                        onPressed: () async {
                          if (!_same) return;
                          await Clipboard.setData(ClipboardData(text: payload));
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('نسخ محتوى QR')),
                    if (signedPayload != null)
                      TextButton(
                          onPressed: () async {
                            if (!_same) return;
                            await Clipboard.setData(
                                ClipboardData(text: signedPayload));
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('نسخ الحزمة الموقعة السرية')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر إنشاء رمز صالح؛ تحقق من سريان الإفادة وسياسة الإصدار والحصة اليومية (UTC).');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _same) await _run('grants');
  }

  Future<void> _revokeAllGrants() async {
    if (_busy || !_same) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إبطال جميع رموز المشاركة'),
                content: const Text(
                    'ستتوقف كل الرموز السابقة لهذه المؤسسة فورًا، حتى غير المحملة. لا تُلغى الإفادات نفسها ولا يعاد ضبط الحصة اليومية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إبطال الجميع'))
                ]));
    if (yes != true || !mounted || !_same) return;
    setState(() => _busy = true);
    try {
      await _call('academyRevokeAllCertificateGrants',
          {'institutionId': _institution.text.trim()});
      if (mounted && _same) {
        setState(() {
          _grants.clear();
          _grantCursor = null;
          _message = 'أُبطلت جميع الرموز السابقة.';
        });
      }
    } catch (_) {
      if (mounted && _same) setState(() => _message = 'تعذر إبطال الرموز.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeGrant(Map<String, dynamic> row) async {
    if (_busy || !_same) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إبطال رمز المشاركة'),
                content: const Text(
                    'لن يسمح الرمز بالتحقق بعد الإبطال؛ الإفادة نفسها لا تلغى.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إبطال'))
                ]));
    if (yes != true || !mounted || !_same) return;
    setState(() => _busy = true);
    try {
      await _call('academyRevokeCertificateGrant', {
        'institutionId': _institution.text.trim(),
        'grantId': row['grantId']
      });
    } catch (_) {
      if (mounted && _same) setState(() => _message = 'تعذر إبطال الرمز.');
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _same) await _run('grants');
  }

  Future<void> _printVerified(Map<String, dynamic> row) async {
    if (_busy ||
        !_same ||
        widget.rootAdmin ||
        widget.verificationOnly ||
        row['code'] is! String) {
      return;
    }
    final institution = _institution.text.trim();
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('نسخة PDF للإفادة'),
                content: const Text(
                    'سيعاد التحقق من اعتمادك قبل التصدير. النسخة لا تتضمن اسم الطالب أو رمز مشاركة أو توقيعًا إلكترونيًا. لا تشاركها إلا باختيارك.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تحقق واطبع'))
                ]));
    if (accepted != true || !mounted || !_same) return;
    setState(() => _busy = true);
    try {
      final verified = await _call('academyVerifyCompletionCertificate', {
        'institutionId': institution,
        'code': row['code'],
        'claimantUid': _uid
      });
      if (!mounted || !_same) return;
      final bytes = await AcademyCertificatePrint.render(
          verified, institution, DateTime.now());
      if (!mounted || !_same) return;
      await Printing.layoutPdf(
          onLayout: (_) async {
            if (!_same) throw StateError('account');
            return bytes;
          },
          name: 'academy_completion_statement');
    } catch (_) {
      if (mounted && _same) {
        setState(() =>
            _message = 'تعذر تصدير الإفادة؛ تحقق من السريان ودعم الطباعة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _card(Map<String, dynamic> row) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.workspace_premium_outlined, size: 32),
            Text('${row['courseTitle']}',
                style: Theme.of(context).textTheme.titleLarge),
            Text('إكمال ${row['lessonCount']} درسًا • ${row['completedOn']}'),
            Text(row['status'] == 'revoked'
                ? 'ملغاة'
                : 'مسجلة — تحقق من السريان قبل استخدامها'),
            if (row['code'] is String && widget.rootAdmin)
              OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          _code.text = row['code'] as String;
                          _run('history');
                        },
                  child: const Text('معاينة سجل الإصدار والإلغاء')),
            if (row['code'] is String &&
                !widget.rootAdmin &&
                !widget.verificationOnly &&
                row['status'] == 'active')
              OutlinedButton.icon(
                  onPressed: _busy ? null : () => _printVerified(row),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('تحقق ثم تصدير PDF / طباعة')),
            if (row['code'] is String &&
                !widget.rootAdmin &&
                !widget.verificationOnly &&
                row['status'] == 'active')
              OutlinedButton.icon(
                  onPressed: _busy ? null : () => _shareGrant(row),
                  icon: const Icon(Icons.privacy_tip_outlined),
                  label: const Text('إنشاء رمز مشاركة مؤقت دون معرف الحساب')),
            if (row['code'] is String &&
                !widget.rootAdmin &&
                !widget.verificationOnly &&
                row['status'] == 'active')
              OutlinedButton.icon(
                  onPressed:
                      _busy ? null : () => _shareGrant(row, signed: true),
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text(
                      'إنشاء حزمة مشاركة موقعة مؤقتة (تحتاج إعداد المفتاح)')),
            if (row['code'] is String) ...[
              SelectableText('${row['code']}'),
              if (!widget.rootAdmin && !widget.verificationOnly)
                OutlinedButton.icon(
                    onPressed: () async {
                      if (!_same) return;
                      await Clipboard.setData(ClipboardData(
                          text:
                              'رمز الإفادة: ${row['code']}\nمعرف صاحب الإفادة: $_uid\nالمؤسسة: ${widget.institutionId}'));
                      if (mounted && _same) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text(
                                'تم نسخ الرمز ومعرف حسابك للمشاركة الاختيارية.')));
                      }
                    },
                    icon: const Icon(Icons.copy),
                    label:
                        const Text('نسخ الطريقة القديمة (تتضمن معرف الحساب)'))
            ],
          ])));
  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: Text(widget.rootAdmin
                  ? 'سجل إفادات الإكمال'
                  : 'إفادات إكمال الدورات')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'إفادة إكمال داخلية تستند إلى الاعتماد الموثق للدورة. لا تمثل شهادة اعتماد خارجي أو درجة رسمية. التحقق داخل المؤسسة برمز مؤقت خاص أو بالطريقة السابقة التي تتطلب مشاركة معرف الحساب.'),
            if (!_same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              if (widget.rootAdmin) ...[
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _institution,
                    enabled: !_busy,
                    onChanged: (_) => setState(() {
                          _result = null;
                          _items.clear();
                          _history = [];
                          _cursor = null;
                          _code.clear();
                        }),
                    decoration:
                        const InputDecoration(labelText: 'معرف المؤسسة')),
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _registryStatus,
                    decoration: const InputDecoration(
                        labelText: 'حالة الإفادات المسجلة'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('الجميع')),
                      DropdownMenuItem(
                          value: 'active',
                          child: Text('مسجلة — تحقق من السريان')),
                      DropdownMenuItem(value: 'revoked', child: Text('ملغاة'))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _registryStatus = v;
                                _items.clear();
                                _cursor = null;
                              });
                            }
                          }),
                OutlinedButton(
                    onPressed: _busy ? null : () => _run('registry'),
                    child: const Text('عرض سجل المؤسسة')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _run('cleanup'),
                    child: const Text('تنظيف رموز المشاركة المنتهية (دفعة)')),
                for (final row in _items) _card(row),
                if (_cursor != null)
                  OutlinedButton(
                      onPressed: _busy ? null : () => _run('registryMore'),
                      child: const Text('صفحة إضافية'))
              ],
              if (!widget.rootAdmin &&
                  widget.courseId != null &&
                  widget.cohortId != null)
                FilledButton.icon(
                    onPressed: _busy ? null : () => _run('issue'),
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('إصدار إفادة الدورة المعتمدة')),
              if (!widget.rootAdmin && !widget.verificationOnly)
                OutlinedButton(
                    onPressed: _busy ? null : () => _run('list'),
                    child: const Text('تحديث إفاداتي')),
              if (_result != null) _card(_result!),
              for (final e in _history)
                ListTile(
                    title: Text(e['action'] == 'issued' ? 'إصدار' : 'إلغاء'),
                    subtitle: Text(
                        'المراجعة ${e['revision']} • ${e['actor']}\n${e['reason'] ?? ''}')),
              const SizedBox(height: 16),
              Text(widget.rootAdmin ? 'إلغاء الإفادة' : 'التحقق من إفادة',
                  style: Theme.of(context).textTheme.titleLarge),
              if (!widget.rootAdmin)
                SwitchListTile(
                    value: _useGrant,
                    onChanged:
                        _busy ? null : (v) => setState(() => _useGrant = v),
                    title: const Text('التحقق برمز مؤقت خاص')),
              if (!widget.rootAdmin && _useGrant)
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.bulk)
                    ],
                    controller: _grantToken,
                    enabled: !_busy,
                    onChanged: (_) => setState(() {
                          _result = null;
                          _message = null;
                        }),
                    decoration: const InputDecoration(
                        labelText: 'رمز المشاركة أو QR أو الحزمة الموقعة')),
              if (widget.rootAdmin || !_useGrant)
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _code,
                    enabled: !_busy,
                    onChanged: (_) => setState(() => _result = null),
                    decoration: const InputDecoration(
                        labelText: 'رمز التحقق (32 حرفًا)')),
              if (widget.rootAdmin) ...[
                OutlinedButton(
                    onPressed: _busy ? null : () => _run('inspect'),
                    child: const Text('معاينة الإفادة أولًا')),
                TextField(
                    controller: _reason,
                    enabled: !_busy,
                    maxLength: 500,
                    decoration: const InputDecoration(
                        labelText: 'سبب الإلغاء (12 حرفًا على الأقل)')),
                FilledButton(
                    onPressed: _busy ||
                            _result?['status'] != 'active' ||
                            _result?['code'] != _code.text.trim()
                        ? null
                        : _confirmRevocation,
                    child: const Text('إلغاء الإفادة'))
              ] else ...[
                if (!_useGrant)
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _claimant,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                          labelText: 'معرف صاحب الإفادة الذي شاركه معك')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _run('verify'),
                    child: const Text('تحقق من السريان')),
                if (!widget.verificationOnly) ...[
                  const Divider(),
                  Text('إفاداتي',
                      style: Theme.of(context).textTheme.titleLarge),
                  for (final row in _items) _card(row),
                  if (_cursor != null)
                    OutlinedButton(
                        onPressed: _busy ? null : () => _run('more'),
                        child: const Text('المزيد')),
                  const Divider(),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _run('grants'),
                      child: const Text('إدارة رموز المشاركة')),
                  if (_remainingToday != null)
                    Text(
                        'متبقي $_remainingToday من $_dailyLimit رموز اليوم (UTC) • الحد الأقصى $_maxHours ساعة${_issuanceEnabled ? '' : ' • الإصدار معطل'}'),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _revokeAllGrants,
                      icon: const Icon(Icons.lock_reset),
                      label: const Text('إبطال جميع رموز المشاركة')),
                  for (final g in _grants)
                    ListTile(
                        title: Text('إفادة ${g['certificateCode']}'),
                        subtitle: Text(
                            '${g['status'] == 'revoked' ? 'مبطل' : 'ينتهي'}: ${DateTime.fromMillisecondsSinceEpoch(g['expiresAtMs'] as int).toLocal()}'),
                        trailing: g['status'] == 'active'
                            ? TextButton(
                                onPressed: _busy ? null : () => _revokeGrant(g),
                                child: const Text('إبطال'))
                            : null),
                  if (_grantCursor != null)
                    OutlinedButton(
                        onPressed: _busy ? null : () => _run('grantsMore'),
                        child: const Text('مزيد من الرموز'))
                ]
              ],
            ],
          ])));
}
