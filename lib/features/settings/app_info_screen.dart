import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_version.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../home/home_doctor_screen.dart';

/// Settings → language, support and about, in one screen with three tabs.
///
/// Everything shown is read from the running application: version, build
/// mode, platform, whether cloud services are configured and whether the
/// local data belongs to a signed-in account. No personal data is shown or
/// copied (no account id, email or records).
class AppInfoScreen extends StatelessWidget {
  const AppInfoScreen(
      {super.key,
      required this.store,
      this.initialTab = aboutTab,
      this.cloudReady});
  final LocalStore store;
  final int initialTab;

  /// Test seam; defaults to `Firebase.apps.isNotEmpty`.
  final bool? cloudReady;

  static const languageTab = 0, supportTab = 1, aboutTab = 2;

  static String buildMode() => kReleaseMode
      ? 'إصدار نهائي'
      : kProfileMode
          ? 'قياس أداء'
          : 'تطوير';

  static String platform() {
    if (kIsWeb) return 'الويب';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'أندرويد',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.windows => 'ويندوز',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.linux => 'لينكس',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  /// Plain-text diagnostics for support requests, without personal data.
  static String diagnostics(
          {required bool cloud, required bool signedInScope}) =>
      [
        'أكاديمية الآفاق الذكية — معلومات الدعم',
        'الإصدار: ${AppVersion.label}',
        'نوع البناء: ${buildMode()}',
        'المنصة: ${platform()}',
        'الخدمات السحابية: ${cloud ? 'مهيأة' : 'غير مهيأة (وضع محلي)'}',
        'نطاق البيانات المحلية: ${signedInScope ? 'حساب مسجّل' : 'الجهاز (ضيف/محلي)'}',
        'لغة الواجهة: العربية (من اليمين إلى اليسار)',
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    final cloud = cloudReady ?? Firebase.apps.isNotEmpty;
    final signedInScope = store.activeAccount != null;
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AcademyAppBar(
          title: const Text('اللغة والدعم وحول التطبيق'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.translate), text: 'اللغة'),
            Tab(icon: Icon(Icons.support_agent_outlined), text: 'الدعم'),
            Tab(icon: Icon(Icons.info_outline), text: 'حول التطبيق'),
          ]),
        ),
        body: TabBarView(children: [
          ListView(padding: const EdgeInsets.all(16), children: const [
            HorizonListRow(
                leading: Icon(Icons.check_circle_outline),
                title: Text('العربية'),
                subtitle: Text('لغة الواجهة الحالية، من اليمين إلى اليسار'),
                selected: true),
            SizedBox(height: 12),
            Text(
                'هذا الإصدار يدعم واجهة عربية فقط، فنصوص الشاشات مكتوبة بالعربية مباشرة. '
                'لا توجد ترجمة لغات أخرى بعد، ولذلك لا يعرض التطبيق خيار تبديل لا يعمل. '
                'يمكنك كتابة المحتوى وأسماء الدروس والملاحظات بأي لغة.'),
          ]),
          ListView(padding: const EdgeInsets.all(16), children: [
            Text('معلومات الدعم', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            SelectableText(
                diagnostics(cloud: cloud, signedInScope: signedInScope)),
            const SizedBox(height: 12),
            HorizonFlow(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(
                        text: diagnostics(
                            cloud: cloud, signedInScope: signedInScope)));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text(
                              'نُسخت معلومات الدعم، ولا تتضمن بيانات شخصية.')));
                    }
                  },
                  icon: const Icon(Icons.copy_all_outlined),
                  label: const Text('نسخ معلومات الدعم')),
              OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => HomeDoctorScreen(store: store))),
                  icon: const Icon(Icons.health_and_safety_outlined),
                  label: const Text('فحص صحة الأنظمة')),
            ]),
            const SizedBox(height: 16),
            const Text(
                'للمساعدة في حسابك أو صلاحياتك أو درجاتك تواصل مع إدارة مؤسستك التعليمية، '
                'وأرفق معلومات الدعم أعلاه. الفحص لا يعدّل بياناتك.'),
          ]),
          ListView(padding: const EdgeInsets.all(16), children: [
            Text('أكاديمية الآفاق الذكية للتعليم والتدريب الشامل',
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            HorizonListRow(
                leading: const Icon(Icons.tag),
                title: const Text('الإصدار'),
                subtitle: Text(AppVersion.label)),
            HorizonListRow(
                leading: const Icon(Icons.build_outlined),
                title: const Text('نوع البناء والمنصة'),
                subtitle: Text('${buildMode()} • ${platform()}')),
            HorizonListRow(
                leading: Icon(cloud
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined),
                title: const Text('وضع البيانات'),
                subtitle: Text(cloud
                    ? 'الخدمات السحابية مهيأة؛ البيانات المحلية محفوظة على الجهاز أيضًا'
                    : 'وضع محلي: البيانات محفوظة على هذا الجهاز فقط')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'أكاديمية الآفاق الذكية',
                    applicationVersion: AppVersion.label),
                icon: const Icon(Icons.gavel_outlined),
                label: const Text('تراخيص المكونات مفتوحة المصدر')),
          ]),
        ]),
      ),
    );
  }
}
