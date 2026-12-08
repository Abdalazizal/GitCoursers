import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_learning_inbox_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Owner-only provider calendar integration; all tokens stay encrypted on server.
/// Incoming changes are reviewed, NEVER silently written to approved schedules.
class AcademyCalendarConnectScreen extends StatelessWidget {
  const AcademyCalendarConnectScreen(
      {super.key, required this.courseId, required this.weekId, this.cohortId});

  final String courseId, weekId;
  final String? cohortId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مزامنة التقويم والتنبيهات',
      builder: (_) => _AcademyCalendarConnectScreenBody(
          courseId: courseId, weekId: weekId, cohortId: cohortId));
}

class _AcademyCalendarConnectScreenBody extends StatefulWidget {
  const _AcademyCalendarConnectScreenBody(
      {required this.courseId, required this.weekId, required this.cohortId});

  final String courseId, weekId;
  final String? cohortId;

  @override
  State<_AcademyCalendarConnectScreenBody> createState() =>
      _AcademyCalendarConnectState();
}

class _AcademyCalendarConnectState
    extends State<_AcademyCalendarConnectScreenBody> {
  final _cohort = TextEditingController();
  String? _inst, _uid, _role, _deviceId, _error;
  bool _busy = false, _pushEnabled = false;
  final _connected = <String, bool>{'google': false, 'microsoft': false};
  final _reviews = <String, List<Map<String, dynamic>>>{};
  StreamSubscription<String>? _refreshSubscription;
  StreamSubscription<User?>? _authSubscription;
  final _devices = <Map<String, dynamic>>[];
  bool _invalid = false;
  bool? _pushAllowed;
  int? _deviceCap;
  StreamSubscription<RemoteMessage>? _messageSubscription;
  static const _webVapid = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');
  bool get _staff => _role == 'teacher' || _role == 'admin';
  @override
  void initState() {
    super.initState();
    _cohort.text = widget.cohortId ?? '';
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && _uid != null && u?.uid != _uid) {
        _refreshSubscription?.cancel();
        _messageSubscription?.cancel();
        setState(() {
          _invalid = true;
          _pushEnabled = false;
          _reviews.clear();
          _devices.clear();
          _connected.updateAll((k, v) => false);
          _cohort.clear();
          _error = null;
        });
      }
    });
    _identity();
  }

  @override
  void dispose() {
    _refreshSubscription?.cancel();
    _messageSubscription?.cancel();
    _authSubscription?.cancel();
    _cohort.dispose();
    super.dispose();
  }

  Future<void> _identity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد مؤكد');
      }
      final claims = (await user.getIdTokenResult()).claims;
      if (claims?['institutionId'] is! String ||
          !const {'admin', 'teacher', 'student'}.contains(claims?['role'])) {
        throw StateError('هذا الحساب لا يملك عضوية أكاديمية مؤسسية');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) {
        return;
      }
      setState(() {
        _inst = claims!['institutionId'] as String;
        _uid = user.uid;
        _role = '${claims['role']}';
      });
      await _loadPushPolicy();
      if (_staff) await _status();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(
      String fn, Map<String, dynamic> data) async {
    if (_invalid ||
        _inst == null ||
        FirebaseAuth.instance.currentUser?.uid != _uid) {
      throw StateError('انتهت صلاحية حساب المستخدم');
    }
    await ensureAcademyAppCheck();
    if (_invalid || FirebaseAuth.instance.currentUser?.uid != _uid) {
      throw StateError('account changed');
    }
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(fn)
        .call(<String, dynamic>{
      'institutionId': _inst,
      'courseId': widget.courseId,
      'weekId': widget.weekId,
      ...data
    });
    if (_invalid || FirebaseAuth.instance.currentUser?.uid != _uid) {
      throw StateError('account changed');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _do(Future<void> Function() work) async {
    if (_busy || _invalid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إتمام الطلب: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _status() async {
    if (!_staff) return;
    await _do(() async {
      for (final provider in const ['google', 'microsoft']) {
        final data = await _call('academyCalendarConnect',
            {'action': 'status', 'provider': provider});
        if (mounted) {
          setState(() => _connected[provider] = data['connected'] == true);
        }
      }
    });
  }

  Future<void> _connect(String provider) async => _do(() async {
        final data = await _call('academyCalendarConnect',
            {'action': 'start', 'provider': provider});
        final uri = Uri.tryParse('${data['url']}');
        if (uri == null ||
            uri.scheme != 'https' ||
            !const {'accounts.google.com', 'login.microsoftonline.com'}
                .contains(uri.host)) {
          throw StateError('رابط تفويض غير معروف');
        }
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          await Clipboard.setData(ClipboardData(text: uri.toString()));
          if (mounted) {
            setState(
                () => _error = 'تعذر فتح المتصفح؛ تم نسخ رابط الربط للحافظة.');
          }
        }
      });

  Future<void> _disconnect(String provider) async => _do(() async {
        final confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('فصل التقويم الخارجي'),
                    content: Text(provider == 'microsoft'
                        ? 'سيُحذف التفويض المخزن لدى الأكاديمية. لإلغاء موافقة حساب Microsoft نفسها، '
                            'احذف إذن التطبيق أيضًا من بوابة صلاحيات Microsoft.'
                        : 'سيحاول النظام إلغاء رمز Google لدى المزود، ثم يحذف رمز الاتصال محليًا. '
                            'لن تُحذف مواعيدك الشخصية أو أحداث التقويم الموجودة.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('فصل الاتصال'))
                    ]));
        if (confirmed != true) return;
        final data = await _call('academyCalendarConnect',
            {'action': 'disconnect', 'provider': provider});
        if (mounted) {
          setState(() {
            _connected[provider] = false;
            _error = data['providerRevocationConfirmed'] == true
                ? 'تم فصل الربط وإلغاء الرمز لدى المزود.'
                : 'تم فصل الربط من النظام. يلزم التحقق من إلغاء الموافقة لدى المزود.';
          });
        }
      });

  Future<void> _sync(String provider) async => _do(() async {
        final data = await _call('academyCalendarReconcile',
            {'action': 'sync', 'provider': provider});
        final numbers =
            Map<String, dynamic>.from(data['summary'] as Map? ?? {});
        if (mounted) {
          setState(() => _error = 'المزامنة: أُنشئ ${numbers['created'] ?? 0}، '
              'حُدّث ${numbers['updated'] ?? 0}، وتحتاج مراجعة ${numbers['remoteChanges'] ?? 0}.');
        }
        await _loadReviews(provider);
      });

  Future<void> _loadReviews(String provider) async {
    final data = await _call(
        'academyCalendarReconcile', {'action': 'inbox', 'provider': provider});
    if (!mounted) return;
    setState(() => _reviews[provider] = [
          for (final item in (data['items'] as List? ?? []))
            Map<String, dynamic>.from(item as Map)
        ]);
  }

  Future<void> _review(
          String provider, Map<String, dynamic> row, bool propose) async =>
      _do(() async {
        final data = await _call('academyCalendarReconcile', {
          'action': propose ? 'proposeRemote' : 'dismiss',
          'provider': provider,
          'reviewId': row['reviewId']
        });
        if (mounted) {
          setState(() => _error = propose
              ? 'أُرسل طلب المراجعة ${data['requestId']} للإدارة. لم يتغير الجدول المعتمد.'
              : 'أُغلقت ملاحظة التغيير دون تعديل الجدول الأكاديمي.');
        }
        await _loadReviews(provider);
      });

  Future<String> _fingerprint(String token) async {
    final hash = await Sha256().hash(utf8.encode(token));
    return hash.bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _register(String token) async {
    final id = await _fingerprint(token);
    if (_deviceId != null && _deviceId != id) {
      await _call('academyCalendarPush',
          {'action': 'unregister', 'deviceId': _deviceId});
    }
    await _call('academyCalendarPush', {
      'action': 'register',
      'deviceId': id,
      'token': token,
      'consent': true,
      'platform': kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.android
              ? 'android'
              : 'ios')
    });
    _deviceId = id;
  }

  Future<void> _enablePush() async => _do(() async {
        if (kIsWeb && _webVapid.isEmpty) {
          throw StateError('يجب ضبط مفتاح Firebase VAPID العام للويب');
        }
        final messaging = FirebaseMessaging.instance;
        final permission = await messaging.requestPermission(
            alert: true, badge: true, sound: true);
        if (permission.authorizationStatus != AuthorizationStatus.authorized &&
            permission.authorizationStatus != AuthorizationStatus.provisional) {
          throw StateError('لم يمنح المستخدم صلاحية الإشعارات');
        }
        final token =
            await messaging.getToken(vapidKey: kIsWeb ? _webVapid : null);
        if (token == null || token.isEmpty) {
          throw StateError('تعذر الحصول على رمز FCM');
        }
        await _register(token);
        final result = await _call('academyCalendarPush', {
          'action': 'subscribe',
          'cohortId': _role == 'student' ? _cohort.text.trim() : null,
          'enabled': true
        });
        if (mounted) {
          setState(() {
            _pushEnabled = true;
            _error =
                'تم الاشتراك. جُهزت ${result['remindersQueued'] ?? 0} مهمة تنبيه.';
          });
        }
        _refreshSubscription ??= messaging.onTokenRefresh.listen((newToken) {
          if (_pushEnabled && mounted) {
            _register(newToken).catchError((Object _) {});
          }
        });
        _messageSubscription ??= FirebaseMessaging.onMessage.listen((message) {
          if (!mounted ||
              _invalid ||
              FirebaseAuth.instance.currentUser?.uid != _uid) {
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content:
                  Text(message.notification?.title ?? 'تنبيه أكاديمي جديد')));
        });
      });
  Future<void> _disablePush() async => _do(() async {
        await _refreshSubscription?.cancel();
        _refreshSubscription = null;
        await _call('academyCalendarPush', {
          'action': 'subscribe',
          'cohortId': _role == 'student' ? _cohort.text.trim() : null,
          'enabled': false
        });
        if (_deviceId != null) {
          await _call('academyCalendarPush',
              {'action': 'unregister', 'deviceId': _deviceId});
        }
        _deviceId = null;
        if (mounted) setState(() => _pushEnabled = false);
      });

  Future<void> _loadPushPolicy() async {
    try {
      final r = await _call('academyCalendarPush', {'action': 'policy'});
      if (mounted && !_invalid) {
        setState(() {
          _pushAllowed = r['allowed'] == true;
          _deviceCap = r['maxDevices'] as int;
        });
      }
    } catch (_) {
      if (mounted && !_invalid) setState(() => _pushAllowed = null);
    }
  }

  Future<void> _loadDevices() async {
    final r = await _call('academyCalendarPush', {'action': 'listDevices'});
    if (mounted && !_invalid) {
      setState(() {
        _devices
          ..clear()
          ..addAll([
            for (final x in r['items'] as List)
              Map<String, dynamic>.from(x as Map)
          ]);
      });
    }
  }

  Future<void> _removeDevice(String recordId) async => _do(() async {
        final yes = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('إيقاف تنبيهات الجهاز'),
                    content: const Text(
                        'سيُلغى ارتباط الجهاز بالتنبيهات. يمكن إعادة تسجيله بموافقة جديدة.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تأكيد'))
                    ]));
        if (yes != true || !mounted || _invalid) return;
        await _refreshSubscription?.cancel();
        _refreshSubscription = null;
        await _call('academyCalendarPush',
            {'action': 'removeDevice', 'recordId': recordId});
        if (mounted && !_invalid) setState(() => _pushEnabled = false);
        await _loadDevices();
      });
  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
          child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('مزامنة التقويم والتنبيهات'),
                  actions: [
                    IconButton(
                        onPressed: _invalid
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const AcademyLearningInboxScreen())),
                        icon: const Icon(Icons.notifications_outlined),
                        tooltip: 'مركز الإشعارات')
                  ]),
              body: _invalid
                  ? const Center(child: Text('تغير الحساب. أعد فتح الشاشة.'))
                  : DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: AcademyProgramVisualIdentity.backgroundFor(
                              Theme.of(context))),
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                    borderRadius: AcademyDesignMetrics.scaled(
                                        context, 20),
                                    gradient: AcademyProgramVisualIdentity
                                        .navigationFor(Theme.of(context))),
                                child: const Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(Icons.sync_alt,
                                          color: Colors.white, size: 36),
                                      SizedBox(height: 7),
                                      Text('اتصالات التقويم الموثوقة',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 19,
                                              fontWeight: FontWeight.bold)),
                                      Text(
                                          'مزامنة أحداث الأكاديمية فقط. التغييرات الخارجية تُراجع '
                                          'ولا تكتب مباشرة فوق جدول معتمد.',
                                          style:
                                              TextStyle(color: Colors.white70)),
                                    ])),
                            if (_busy) const LinearProgressIndicator(),
                            if (_error != null)
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(_error!))),
                            if (_staff) ...[
                              for (final provider in const [
                                'google',
                                'microsoft'
                              ])
                                Card(
                                    child: Padding(
                                        padding: const EdgeInsets.all(13),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                  provider == 'google'
                                                      ? 'Google Calendar'
                                                      : 'Microsoft Outlook',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium),
                                              Text(_connected[provider] == true
                                                  ? 'مرتبط'
                                                  : 'غير مرتبط'),
                                              Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    if (_connected[provider] !=
                                                        true)
                                                      FilledButton.icon(
                                                          onPressed: _busy
                                                              ? null
                                                              : () => _connect(
                                                                  provider),
                                                          icon: const Icon(
                                                              Icons.link),
                                                          label: const Text(
                                                              'ربط الحساب')),
                                                    if (_connected[provider] ==
                                                        true) ...[
                                                      FilledButton.icon(
                                                          onPressed: _busy
                                                              ? null
                                                              : () => _sync(
                                                                  provider),
                                                          icon: const Icon(
                                                              Icons.sync),
                                                          label: const Text(
                                                              'مزامنة الآن')),
                                                      OutlinedButton(
                                                          onPressed: _busy
                                                              ? null
                                                              : () => _do(() =>
                                                                  _loadReviews(
                                                                      provider)),
                                                          child: const Text(
                                                              'التغييرات للمراجعة')),
                                                      OutlinedButton(
                                                          onPressed: _busy
                                                              ? null
                                                              : () =>
                                                                  _disconnect(
                                                                      provider),
                                                          child: const Text(
                                                              'فصل الربط')),
                                                    ],
                                                  ]),
                                              for (final review in _reviews[
                                                      provider] ??
                                                  <Map<String, dynamic>>[]) ...[
                                                const Divider(),
                                                Text(
                                                    'تغيير: ${review['reason']} — ${review['day']}'),
                                                Text(
                                                    'النشاط: ${review['slotId']} • ${review['remote']?['title'] ?? 'محذوف'}'),
                                                HorizonFlow(
                                                    spacing: 8,
                                                    children: [
                                                      if (review['remote']
                                                              is Map &&
                                                          review['remote']
                                                                  ['deleted'] !=
                                                              true)
                                                        TextButton(
                                                            onPressed: _busy
                                                                ? null
                                                                : () => _do(
                                                                        () async {
                                                                      await _call(
                                                                          'academyCalendarReconcile',
                                                                          {
                                                                            'action':
                                                                                'keepLocal',
                                                                            'provider':
                                                                                provider,
                                                                            'reviewId':
                                                                                review['reviewId']
                                                                          });
                                                                      await _loadReviews(
                                                                          provider);
                                                                    }),
                                                            child: const Text(
                                                                'إبقاء موعد الأكاديمية في التقويم')),
                                                      if (review['remote']
                                                              is Map &&
                                                          review['remote']
                                                                  ['deleted'] !=
                                                              true)
                                                        TextButton(
                                                            onPressed: _busy
                                                                ? null
                                                                : () => _review(
                                                                    provider,
                                                                    review,
                                                                    true),
                                                            child: const Text(
                                                                'إنشاء طلب مراجعة أكاديمية')),
                                                      TextButton(
                                                          onPressed: _busy
                                                              ? null
                                                              : () => _review(
                                                                  provider,
                                                                  review,
                                                                  false),
                                                          child: const Text(
                                                              'تجاهل التغيير')),
                                                    ]),
                                              ],
                                            ]))),
                              OutlinedButton.icon(
                                  onPressed: _busy ? null : _status,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('تحديث حالة الاتصالات')),
                            ],
                            const SizedBox(height: 12),
                            Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(13),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('التذكيرات والتنبيهات',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium),
                                          const Text(
                                              'لن تُطلب صلاحية الإشعارات دون ضغطك على تفعيل. '
                                              'يتم التحقق من التسجيل والجدول المعتمد عند الإرسال.'),
                                          if (_pushAllowed == false)
                                            const Text(
                                                'التنبيهات متوقفة وفق سياسة المؤسسة.'),
                                          if (_deviceCap != null)
                                            Text(
                                                'سقف الأجهزة الجديدة: $_deviceCap'),
                                          OutlinedButton(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _do(_loadPushPolicy),
                                              child: const Text(
                                                  'تحديث سياسة التنبيهات')),
                                          if (_role == 'student')
                                            TextField(
                                                inputFormatters: [
                                                  LengthLimitingTextInputFormatter(
                                                      TextLimits.short)
                                                ],
                                                controller: _cohort,
                                                decoration: const InputDecoration(
                                                    labelText:
                                                        'معرّف الشعبة المعتمدة')),
                                          const SizedBox(height: 8),
                                          FilledButton.icon(
                                              onPressed: _busy ||
                                                      (_pushAllowed == false &&
                                                          !_pushEnabled)
                                                  ? null
                                                  : (_pushEnabled
                                                      ? _disablePush
                                                      : _enablePush),
                                              icon: Icon(_pushEnabled
                                                  ? Icons.notifications_off
                                                  : Icons.notifications_active),
                                              label: Text(_pushEnabled
                                                  ? 'تعطيل إشعارات هذا الجهاز'
                                                  : 'السماح بالإشعارات والاشتراك')),
                                          const SizedBox(height: 8),
                                          OutlinedButton.icon(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _do(_loadDevices),
                                              icon: const Icon(Icons.devices),
                                              label: const Text(
                                                  'إدارة أجهزتي المسجلة')),
                                          for (final d in _devices)
                                            ListTile(
                                                title: Text('${d['platform']}'),
                                                subtitle: Text(d['active'] ==
                                                        true
                                                    ? 'مرتبط بالحساب'
                                                    : 'يحتاج إعادة التسجيل'),
                                                trailing: IconButton(
                                                    tooltip: 'إزالة الجهاز',
                                                    onPressed: _busy
                                                        ? null
                                                        : () => _removeDevice(
                                                            d['recordId']
                                                                as String),
                                                    icon: const Icon(
                                                        Icons.link_off))),
                                          const Text(
                                              'يلزم إعادة تسجيل الأجهزة القديمة بعد التحديث لحماية ارتباط الجهاز بحساب واحد.'),
                                          const Text(
                                              'تنبيه الويب في الخلفية يحتاج Service Worker ومفتاح VAPID '
                                              'مضبوطين في نشر التطبيق. لا يمكن ضمان وصول Push إذا منع المتصفح '
                                              'الإشعارات أو كان الجهاز غير متصل.'),
                                        ]))),
                          ])))));
}
