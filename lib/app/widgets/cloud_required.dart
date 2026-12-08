import 'academy_app_bar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

/// Opens [builder] only when cloud services (Firebase) are initialised.
///
/// In local mode, or when the cloud configuration is missing, it shows an
/// explanation page instead of building a screen that would fail. The screen
/// widget itself is created lazily, so its state never touches Firebase.
class CloudRequired extends StatelessWidget {
  const CloudRequired(
      {super.key, required this.title, required this.builder, this.ready});
  final String title;
  final WidgetBuilder builder;

  /// Test seam; defaults to `Firebase.apps.isNotEmpty`.
  final bool? ready;

  @override
  Widget build(BuildContext context) {
    if (ready ?? Firebase.apps.isNotEmpty) return builder(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AcademyAppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: scheme.primary),
              const SizedBox(height: 12),
              Text('«$title» يتطلب حسابًا متصلًا بخدمة الحسابات',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text(
                  'التطبيق يعمل الآن بالوضع المحلي أو أن خدمة الحسابات غير مهيأة. سجّل الدخول بحسابك عند توفر الاتصال للوصول إلى هذه الوظيفة. بياناتك المحلية لم تتأثر.',
                  textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Result of resolving the signed-in account's institution.
enum InstitutionLookup { signedOut, noInstitution, ready }

/// [CloudRequired] for screens scoped to the signed-in user's institution.
///
/// The institution comes from the verified ID token claim `institutionId`
/// (set by the server's role policy), never from user input. Without a
/// signed-in, verified account, or without an institution claim, it explains
/// why instead of opening a screen whose server calls would be refused.
class InstitutionScoped extends StatefulWidget {
  const InstitutionScoped(
      {super.key,
      required this.title,
      required this.builder,
      this.ready,
      this.resolve});
  final String title;
  final Widget Function(BuildContext context, String institutionId) builder;

  /// Test seam; defaults to `Firebase.apps.isNotEmpty`.
  final bool? ready;

  /// Test seam; defaults to reading the current user's token claims.
  final Future<(InstitutionLookup, String?)> Function()? resolve;

  @override
  State<InstitutionScoped> createState() => _InstitutionScopedState();
}

class _InstitutionScopedState extends State<InstitutionScoped> {
  Future<(InstitutionLookup, String?)>? _lookup;

  bool get _ready => widget.ready ?? Firebase.apps.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_ready) _lookup = (widget.resolve ?? _fromToken)();
  }

  static Future<(InstitutionLookup, String?)> _fromToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !user.emailVerified) {
      return (InstitutionLookup.signedOut, null);
    }
    final id = (await user.getIdTokenResult()).claims?['institutionId'];
    return id is String && id.trim().isNotEmpty
        ? (InstitutionLookup.ready, id)
        : (InstitutionLookup.noInstitution, null);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return CloudRequired(
          title: widget.title, ready: false, builder: (_) => const SizedBox());
    }
    return FutureBuilder<(InstitutionLookup, String?)>(
        future: _lookup,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return Scaffold(
                appBar: AcademyAppBar(title: Text(widget.title)),
                body: const Center(child: CircularProgressIndicator()));
          }
          final (state, id) =
              snap.data ?? (InstitutionLookup.noInstitution, null);
          if (snap.hasError) {
            return _explain(
                context,
                Icons.sync_problem_outlined,
                'تعذر التحقق من حسابك الآن',
                'تحقق من الاتصال ثم أعد فتح «${widget.title}».');
          }
          return switch (state) {
            InstitutionLookup.ready => widget.builder(context, id!),
            InstitutionLookup.signedOut => _explain(
                context,
                Icons.login_outlined,
                'سجّل الدخول بحساب موثّق لفتح «${widget.title}»',
                'هذه الوظيفة مرتبطة بسجلاتك في مؤسستك على الخادم. بياناتك المحلية لم تتأثر.'),
            InstitutionLookup.noInstitution => _explain(
                context,
                Icons.apartment_outlined,
                'حسابك غير مرتبط بمؤسسة تعليمية بعد',
                'تُفتح «${widget.title}» بعد أن تربط إدارة مؤسستك حسابك بها.'),
          };
        });
  }

  Widget _explain(
      BuildContext context, IconData icon, String headline, String body) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AcademyAppBar(title: Text(widget.title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 48, color: scheme.primary),
              const SizedBox(height: 12),
              Text(headline,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
    );
  }
}
