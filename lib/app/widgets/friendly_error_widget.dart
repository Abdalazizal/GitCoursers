import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Replaces Flutter's release-mode grey box when a screen fails to build.
///
/// The V6.206 functional sweep found screens that failed to build without
/// Firebase and showed only a blank grey area, with no message and no way
/// back. In release and profile builds this widget explains the failure in
/// Arabic and offers a working back action. Debug builds keep Flutter's
/// detailed error screen for developers.
class FriendlyErrorWidget extends StatelessWidget {
  const FriendlyErrorWidget({super.key, required this.details});
  final FlutterErrorDetails details;

  static void install() {
    if (kDebugMode) return;
    ErrorWidget.builder = (details) => FriendlyErrorWidget(details: details);
  }

  /// A cloud configuration error gets a specific, actionable explanation.
  static bool isCloudUnavailable(Object error) {
    final text = error.toString();
    return text.contains('no-app') ||
        text.contains('Firebase.initializeApp') ||
        text.contains('No Firebase App');
  }

  @override
  Widget build(BuildContext context) {
    final cloud = isCloudUnavailable(details.exception);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(cloud ? Icons.cloud_off_outlined : Icons.error_outline,
                    size: 48, color: scheme.primary),
                const SizedBox(height: 12),
                Text(
                    cloud
                        ? 'هذا الجزء يتطلب خدمة الحسابات'
                        : 'تعذر عرض هذا الجزء',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                    cloud
                        ? 'خدمة الحسابات غير مهيأة أو أن التطبيق في الوضع المحلي. بياناتك المحلية لم تتأثر.'
                        : 'حدث خطأ غير متوقع أثناء عرض الشاشة. لم تُحذف أي بيانات؛ ارجع وأعد المحاولة.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 16),
                Builder(
                    builder: (context) => FilledButton.icon(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: const Text('رجوع'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
