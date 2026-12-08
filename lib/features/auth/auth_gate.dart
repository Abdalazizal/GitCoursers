import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../security/app_lock_gate.dart';
import '../administration/delegated_policy_backup_screen.dart';
import '../administration/foundation_enterprise_report_screen.dart';
import '../administration/foundation_admin_screen.dart';
import '../administration/foundation_my_security_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../home/home_screen.dart';
import '../../app/appearance.dart';
import '../../app/brand/academy_brand.dart';
import '../../core/security/access_policy.dart';

class AuthGate extends StatefulWidget {
  const AuthGate(
      {super.key,
      required this.store,
      required this.appearance,
      required this.onToggleTheme});
  final LocalStore store;
  final Appearance appearance;
  final VoidCallback onToggleTheme;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _users = FirebaseAuth.instance.userChanges();
  AsyncSnapshot<User?>? _lastSnapshot;
  Future<IdTokenResult>? _token;
  bool _initialSessionSeen = false, _confirmed = false;
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: _users,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Scaffold(
                body: Center(child: Text('تعذر الاتصال بخدمة الحسابات')));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          final user = snapshot.data;
          if (!_initialSessionSeen) {
            _initialSessionSeen = true;
            _confirmed = user == null;
          }
          if (user == null) {
            _confirmed = true;
            _lastSnapshot = null;
            _token = null;
            return const SignInScreen();
          }
          if (!_confirmed) {
            return Scaffold(
                body: SafeArea(
                    child: Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AcademyBrandMark(size: 88),
                                  const SizedBox(height: 20),
                                  Text('تسجيل الدخول',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall),
                                  const SizedBox(height: 8),
                                  const Text('توجد جلسة محفوظة على هذا الجهاز'),
                                  const SizedBox(height: 20),
                                  FilledButton.icon(
                                      onPressed: () =>
                                          setState(() => _confirmed = true),
                                      icon: const Icon(Icons.login_rounded),
                                      label: const Text('متابعة الجلسة')),
                                  TextButton(
                                      onPressed: () async {
                                        try {
                                          await FirebaseAuth.instance.signOut();
                                        } catch (_) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(const SnackBar(
                                                    content: Text(
                                                        'تعذر تسجيل الخروج')));
                                          }
                                        }
                                      },
                                      child: const Text('استخدام حساب آخر')),
                                ])))));
          }
          if (!user.emailVerified) {
            return Scaffold(
                appBar: AcademyAppBar(title: const Text('تأكيد البريد')),
                body: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('تحقق من بريدك الإلكتروني ثم سجّل الدخول مجدداً.'),
                  FilledButton(
                      onPressed: () => user.sendEmailVerification(),
                      child: const Text('إعادة إرسال رابط التحقق')),
                  TextButton(
                      onPressed: () async {
                        try {
                          await user.reload();
                          await FirebaseAuth.instance.currentUser
                              ?.getIdToken(true);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('تعذر تحديث حالة التحقق')));
                          }
                        }
                      },
                      child: const Text('تحديث حالة التحقق')),
                  TextButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('تسجيل الخروج')),
                ])));
          }
          if (!identical(_lastSnapshot, snapshot)) {
            final refreshForNewAccount = _lastSnapshot?.data?.uid != user.uid;
            _lastSnapshot = snapshot;
            _token = user.getIdTokenResult(refreshForNewAccount);
          }
          return FutureBuilder<IdTokenResult>(
              future: _token,
              builder: (context, token) {
                if (token.hasError) {
                  return Scaffold(
                      body: Center(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('تعذر التحقق من الصلاحيات'),
                    OutlinedButton(
                        onPressed: () => setState(
                            () => _token = user.getIdTokenResult(true)),
                        child: const Text('إعادة المحاولة')),
                    TextButton(
                        onPressed: () => FirebaseAuth.instance.signOut(),
                        child: const Text('تسجيل الخروج')),
                  ])));
                }
                if (token.connectionState != ConnectionState.done ||
                    !token.hasData) {
                  return const Scaffold(
                      body: Center(child: CircularProgressIndicator()));
                }
                final role = token.data!.claims?['role'];
                final access = AccessPolicy.authenticated(
                    role: role, emailVerified: user.emailVerified);
                return AppLockGate(
                    store: widget.store,
                    child: HomeScreen(
                        key: ValueKey(user.uid),
                        store: widget.store,
                        appearance: widget.appearance,
                        onToggleTheme: widget.onToggleTheme,
                        canManageSections: access.canManageSections,
                        accountActions: [
                          Center(
                              child: Text(role == 'admin'
                                  ? 'مدير'
                                  : role == 'teacher'
                                      ? 'معلم'
                                      : 'طالب')),
                          IconButton(
                              tooltip: 'أمان حسابي وخصوصيتي',
                              icon: const Icon(Icons.shield_outlined),
                              onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const FoundationMySecurityScreen()))),
                          if (token.data!.claims?['platformRoot'] == true)
                            IconButton(
                                tooltip: 'إدارة النظام',
                                icon: const Icon(Icons.admin_panel_settings),
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const FoundationAdminScreen()))),
                          if (role == 'admin' &&
                              token.data!.claims?['platformRoot'] != true &&
                              token.data!.claims?['institutionId'] is String)
                            IconButton(
                                tooltip: 'التقارير المفوضة',
                                icon: const Icon(Icons.analytics_outlined),
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            FoundationEnterpriseReportScreen(
                                                delegatedInstitution:
                                                    token.data!.claims![
                                                            'institutionId']
                                                        as String)))),
                          if (role == 'admin' &&
                              token.data!.claims?['platformRoot'] != true &&
                              token.data!.claims?['institutionId'] is String)
                            IconButton(
                                tooltip: 'نسخ السياسات بتفويض',
                                icon: const Icon(Icons.backup_outlined),
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            DelegatedPolicyBackupScreen(
                                                institutionId:
                                                    token.data!.claims![
                                                            'institutionId']
                                                        as String)))),
                          IconButton(
                              tooltip: 'خروج',
                              onPressed: () => FirebaseAuth.instance.signOut(),
                              icon: const Icon(Icons.logout)),
                        ]));
              });
        },
      );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen(
      {super.key,
      this.cloudAvailable = true,
      this.connecting = false,
      this.notConfigured = false,
      this.unsupportedPlatform = false,
      this.onRetry,
      this.onGuest});
  final bool cloudAvailable, connecting;

  /// The build carries no accounts (Firebase) configuration, so signing in
  /// cannot work until it is rebuilt with one (V6.207 phase 7).
  final bool notConfigured;

  /// The accounts service has no implementation for this operating system
  /// (Linux desktop), whatever the configuration.
  final bool unsupportedPlatform;
  final VoidCallback? onRetry, onGuest;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool register = false, busy = false, revealPassword = false;
  String? message;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !widget.cloudAvailable) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (register) {
        final result = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
                email: email.text.trim(), password: password.text);
        await result.user?.sendEmailVerification();
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: email.text.trim(), password: password.text);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => message = e.code == 'too-many-requests'
            ? 'محاولات كثيرة، حاول لاحقًا.'
            : 'تعذر إكمال الطلب. تحقق من البيانات.');
      }
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر الاتصال بالخدمة');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reset() async {
    if (busy || !widget.cloudAvailable) return;
    if (email.text.trim().isEmpty) {
      setState(() => message = 'أدخل البريد أولاً');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await FirebaseAuth.instance
          .sendPasswordResetEmail(email: email.text.trim());
      if (mounted) {
        setState(
            () => message = 'إذا كان الحساب موجوداً، ستصل تعليمات الاستعادة.');
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => message = e.code == 'user-not-found'
            ? 'إذا كان الحساب موجوداً، ستصل تعليمات الاستعادة.'
            : 'تعذر إرسال الطلب');
      }
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر إرسال الطلب');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 570;
    return Scaffold(
        body: DecoratedBox(
      decoration:
          BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Stack(children: [
        PositionedDirectional(
            top: -90,
            end: -85,
            child: IgnorePointer(
                child: Container(
                    width: 270,
                    height: 270,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary.withValues(alpha: .07))))),
        PositionedDirectional(
            bottom: -110,
            start: -80,
            child: IgnorePointer(
                child: Container(
                    width: 315,
                    height: 315,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.secondary.withValues(alpha: .05))))),
        SafeArea(
          child: Center(
              child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
                horizontal: compact ? 14 : 28, vertical: 28),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: HorizonPanel(
                    padding: EdgeInsets.zero,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: AcademyDesignMetrics.scaled(context, 30)),
                    child: Padding(
                        padding: EdgeInsets.all(compact ? 23 : 34),
                        child: AutofillGroup(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              const Center(child: AcademyBrandMark(size: 88)),
                              const SizedBox(height: 15),
                              Center(
                                  child: Text('أكاديمية الآفاق الذكية',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w900))),
                              const SizedBox(height: 5),
                              Center(
                                  child: Text('SMART HORIZONS  •  ACADEMY',
                                      textDirection: TextDirection.ltr,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                              color: scheme.primary,
                                              letterSpacing: 1))),
                              const SizedBox(height: 26),
                              if (!widget.cloudAvailable && !widget.connecting)
                                _CloudUnavailableCard(
                                    notConfigured: widget.notConfigured,
                                    unsupportedPlatform:
                                        widget.unsupportedPlatform,
                                    onRetry: widget.onRetry,
                                    onGuest: widget.onGuest)
                              else ...[
                                Text(
                                    register
                                        ? 'انضم إلى رحلة معرفة جديدة'
                                        : 'مرحباً بعودتك إلى الأكاديمية',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                    textAlign: TextAlign.center),
                                const SizedBox(height: 20),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: email,
                                    enabled: !busy && widget.cloudAvailable,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    textDirection: TextDirection.ltr,
                                    decoration: const InputDecoration(
                                        prefixIcon:
                                            Icon(Icons.alternate_email_rounded),
                                        labelText: 'البريد الإلكتروني')),
                                const SizedBox(height: 13),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: password,
                                    enabled: !busy && widget.cloudAvailable,
                                    obscureText: !revealPassword,
                                    autofillHints: [
                                      register
                                          ? AutofillHints.newPassword
                                          : AutofillHints.password
                                    ],
                                    textDirection: TextDirection.ltr,
                                    onSubmitted: (_) {
                                      if (!busy) submit();
                                    },
                                    decoration: InputDecoration(
                                        prefixIcon: const Icon(
                                            Icons.lock_outline_rounded),
                                        suffixIcon: IconButton(
                                            tooltip: revealPassword
                                                ? 'إخفاء كلمة المرور'
                                                : 'إظهار كلمة المرور',
                                            icon: Icon(revealPassword
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined),
                                            onPressed: () => setState(() =>
                                                revealPassword =
                                                    !revealPassword)),
                                        labelText: 'كلمة المرور')),
                                if (message != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 13),
                                      child: Semantics(
                                          liveRegion: true,
                                          child: Text(message!,
                                              style: TextStyle(
                                                  color: scheme.error)))),
                                const SizedBox(height: 20),
                                FilledButton.icon(
                                    onPressed: busy || !widget.cloudAvailable
                                        ? null
                                        : submit,
                                    icon: busy
                                        ? const SizedBox(
                                            width: 19,
                                            height: 19,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : Icon(register
                                            ? Icons.person_add_alt_rounded
                                            : Icons.login_rounded),
                                    label: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 13),
                                        child: Text(register
                                            ? 'إنشاء الحساب'
                                            : 'تسجيل الدخول'))),
                                const SizedBox(height: 8),
                                TextButton(
                                    onPressed: busy || !widget.cloudAvailable
                                        ? null
                                        : () => setState(() {
                                              register = !register;
                                              message = null;
                                            }),
                                    child: Text(register
                                        ? 'لدي حساب بالفعل'
                                        : 'إنشاء حساب جديد')),
                                if (!register)
                                  TextButton.icon(
                                      onPressed: busy || !widget.cloudAvailable
                                          ? null
                                          : reset,
                                      icon: const Icon(
                                          Icons.help_outline_rounded),
                                      label:
                                          const Text('هل نسيت كلمة المرور؟')),
                                if (widget.connecting) ...[
                                  const Divider(height: 26),
                                  const Text('جارٍ تجهيز خدمة الحسابات…',
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 8),
                                  const LinearProgressIndicator(),
                                ],
                              ],
                              const Divider(height: 26),
                              Text(
                                  'يُستخدم الاتصال الآمن فقط عند تهيئة خدمة الحسابات؛ البيانات المحلية تبقى على جهازك.',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall),
                            ]))))),
          )),
        ),
      ]),
    ));
  }
}

/// What the sign-in screen shows when accounts cannot be used (V6.207
/// phase 7): a plain explanation and the two ways forward, instead of a
/// disabled form. Technical detail stays folded away for administrators.
enum _CloudGap { notConfigured, unsupportedPlatform, unreachable }

class _CloudUnavailableCard extends StatelessWidget {
  const _CloudUnavailableCard(
      {required this.notConfigured,
      required this.unsupportedPlatform,
      this.onRetry,
      this.onGuest});
  final bool notConfigured, unsupportedPlatform;
  final VoidCallback? onRetry, onGuest;

  _CloudGap get gap => unsupportedPlatform
      ? _CloudGap.unsupportedPlatform
      : notConfigured
          ? _CloudGap.notConfigured
          : _CloudGap.unreachable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, title, body, admin) = switch (gap) {
      _CloudGap.notConfigured => (
          Icons.cloud_off_outlined,
          'الحسابات غير مفعّلة في هذه النسخة',
          'بُنيت هذه النسخة دون ربطها بخدمة الحسابات، فلا يمكن تسجيل الدخول أو إنشاء حساب بها. يمكنك استخدام الأكاديمية على هذا الجهاز الآن، وتبقى بياناتك محفوظة عليه.',
          'لم تُمرَّر إعدادات Firebase عند بناء هذه النسخة. ابنِها بملف الإعداد على أي منصة:\nflutter build <المنصة> --dart-define-from-file=config/firebase.json\nالخطوات في config/README_AR.md.'
        ),
      _CloudGap.unsupportedPlatform => (
          Icons.desktop_access_disabled_outlined,
          'الحسابات غير متاحة على لينكس بعد',
          'خدمة الحسابات لا تعمل على أنظمة لينكس حتى الآن. استخدم الأكاديمية على هذا الجهاز محليًا، وسجّل الدخول بحسابك من نسخة الويب أو ويندوز أو الهاتف.',
          'مكتبات Firebase الرسمية لا تدعم لينكس سطح المكتب. نسخة لينكس تعمل بالوضع المحلي فقط، ونسخة الويب تعمل على متصفحات لينكس بالحسابات كاملة.'
        ),
      _CloudGap.unreachable => (
          Icons.wifi_off_rounded,
          'تعذّر الوصول إلى خدمة الحسابات',
          'تحقق من اتصال الإنترنت ثم أعد المحاولة. يمكنك متابعة العمل على هذا الجهاز في الأثناء، وتبقى بياناتك محفوظة عليه.',
          'إعدادات Firebase موجودة، لكن الاتصال لم يكتمل (انقطاع الشبكة أو انتهاء المهلة).'
        ),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: .06),
            borderRadius: AcademyDesignMetrics.scaled(context, 18),
            border: Border.all(color: scheme.outlineVariant)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
                child: Text(title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 8),
          Text(body, style: theme.textTheme.bodyMedium?.copyWith(height: 1.6)),
        ]),
      ),
      const SizedBox(height: 16),
      if (onGuest != null)
        FilledButton.icon(
            onPressed: onGuest,
            icon: const Icon(Icons.phone_android_rounded),
            label: const Text('متابعة محلية دون حساب')),
      // Retrying only helps when the service is configured and supported.
      if (onRetry != null && gap == _CloudGap.unreachable) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة الاتصال')),
      ],
      const SizedBox(height: 8),
      Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('معلومات لمسؤول النظام',
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(admin,
                textDirection: TextDirection.rtl,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.6)),
          ],
        ),
      ),
    ]);
  }
}
