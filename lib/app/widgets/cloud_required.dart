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
      appBar: AppBar(title: Text(title)),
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
