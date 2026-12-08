import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../academy/assistant/assistant_cloud_client.dart';
import 'foundation_report_design.dart';

class FoundationCertificateKeyRingScreen extends StatelessWidget {
  const FoundationCertificateKeyRingScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'إدارة مفاتيح توقيع الإفادات',
      builder: (_) => _FoundationCertificateKeyRingScreenBody());
}

class _FoundationCertificateKeyRingScreenBody extends StatefulWidget {
  const _FoundationCertificateKeyRingScreenBody();

  @override
  State<_FoundationCertificateKeyRingScreenBody> createState() =>
      _KeyRingState();
}

class _KeyRingState extends State<_FoundationCertificateKeyRingScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _institution = TextEditingController(),
      _key = TextEditingController(),
      _reason = TextEditingController();
  StreamSubscription<User?>? _subscription;
  Map<String, dynamic>? _ring;
  String? _deployment, _message, _loadedInstitution;
  bool _busy = false, _invalid = false;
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
        });
      }
    });
  }

  void _clear() {
    _ring = null;
    _deployment = null;
    _loadedInstitution = null;
    _message = null;
    _key.clear();
    _reason.clear();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _institution.dispose();
    _key.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(String action, [String? keyId]) async {
    if (_busy || !_same) return;
    final id = _institution.text.trim(), reason = _reason.text.trim();
    if (id.isEmpty ||
        action != 'get' && (_loadedInstitution != id || reason.length < 12)) {
      setState(
          () => _message = 'حمّل السجل وأدخل سببًا من 12 حرفًا على الأقل.');
      return;
    }
    final data = <String, dynamic>{'institutionId': id, 'action': action};
    if (action != 'get') {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(action == 'activate'
                      ? 'تفعيل مفتاح جديد'
                      : 'إبطال المفتاح نهائيًا'),
                  content: Text(action == 'activate'
                      ? 'سيصبح المفتاح السابق متقاعدًا. يجب تهيئة المفتاح الخاص الجديد على الخادم قبل التفعيل.'
                      : 'لن تقبل الحزم الموقعة بهذا المفتاح مجددًا. الرمز العادي قد يبقى صالحًا؛ استخدم طوارئ الإفادات لإبطاله أيضًا.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد'))
                  ]));
      if (confirmed != true ||
          !mounted ||
          !_same ||
          _busy ||
          _institution.text.trim() != id) {
        return;
      }
      data.addAll({
        'expectedRevision': _ring?['revision'] ?? 0,
        'key': keyId ?? _key.text.trim(),
        'reason': reason
      });
    }
    setState(() {
      _busy = true;
      _message = null;
      if (action == 'get') _clear();
    });
    try {
      final r = await AssistantCloudClient(_uid!, admin: true)
          .call('foundationCertificateKeyRing', data);
      if (!mounted || !_same || _institution.text.trim() != id) return;
      setState(() {
        _ring = r['ring'] is Map
            ? Map<String, dynamic>.from(r['ring'] as Map)
            : null;
        _loadedInstitution = id;
        if (action == 'get') _deployment = r['deploymentKeyId'] as String?;
        _key.clear();
        _reason.clear();
        _message = 'تم تنفيذ الطلب.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذرت العملية. تحقق من المفتاح العام والمراجعة الحالية وصلاحياتك.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('إدارة مفاتيح توقيع الإفادات')),
          body: !_same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                              'سجل ثقة مستقل لكل مؤسسة. لا تدخل أي مفتاح خاص هنا. سجّل المفتاح العام الحالي أولًا للمحافظة على الحزم السابقة. الحد 12 مفتاحًا لكل مؤسسة.'))),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _institution,
                      enabled: !_busy,
                      onChanged: (_) => setState(_clear),
                      decoration:
                          const InputDecoration(labelText: 'معرف المؤسسة')),
                  FilledButton.icon(
                      onPressed: _busy ? null : () => _run('get'),
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحميل السجل')),
                  if (_loadedInstitution != null) ...[
                    Text('المراجعة: ${_ring?['revision'] ?? 0}'),
                    if (_deployment != null)
                      SelectableText('بصمة مفتاح النشر: $_deployment'),
                    if (_ring == null)
                      const Text('وضع التوافق القديم؛ لم يُنشأ سجل مستقل بعد.'),
                    for (final k in (_ring?['keys'] as List? ?? const []))
                      Card(
                          child: ListTile(
                              leading: Icon(k['status'] == 'active'
                                  ? Icons.verified_user_outlined
                                  : Icons.block),
                              title: Text(k['status'] == 'active'
                                  ? 'نشط'
                                  : k['status'] == 'retired'
                                      ? 'متقاعد'
                                      : 'ملغى'),
                              subtitle: SelectableText('${k['keyId']}'),
                              trailing: k['status'] == 'revoked'
                                  ? null
                                  : IconButton(
                                      tooltip: 'إبطال المفتاح',
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              'revoke', k['keyId'] as String),
                                      icon: const Icon(Icons.block)))),
                    TextField(
                        controller: _key,
                        enabled: !_busy,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 256,
                        decoration: const InputDecoration(
                            labelText: 'المفتاح العام SPKI بصيغة Base64')),
                    TextField(
                        controller: _reason,
                        enabled: !_busy,
                        maxLength: 500,
                        decoration: const InputDecoration(
                            labelText: 'سبب التفعيل أو الإبطال')),
                    FilledButton.icon(
                        onPressed: _busy ? null : () => _run('activate'),
                        icon: const Icon(Icons.key),
                        label: const Text('تفعيل مفتاح جديد')),
                    if (_ring?['activeKeyId'] is String)
                      OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  if (_same) {
                                    await Clipboard.setData(ClipboardData(
                                        text: _ring!['activeKeyId'] as String));
                                  }
                                },
                          icon: const Icon(Icons.copy),
                          label: const Text('نسخ بصمة المفتاح النشط')),
                  ],
                  if (_busy) const LinearProgressIndicator(),
                  if (_message != null) Text(_message!),
                ])));
}
