import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';

import '../../app/appearance.dart';
import '../../app/widgets/cloud_required.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/home/dashboard_settings.dart';
import '../../core/storage/local_store.dart';
import '../administration/foundation_my_security_screen.dart';
import '../home/widgets/dashboard_settings_studio.dart';
import '../notifications/notification_center.dart';
import '../security/app_lock_screen.dart';
import 'app_info_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// «الملف الشخصي ← التفضيلات»: every preference the app actually stores,
/// in one place. Each row opens the screen that owns that preference.
class PreferencesHubScreen extends StatelessWidget {
  const PreferencesHubScreen(
      {super.key, required this.store, required this.appearance});
  final LocalStore store;
  final Appearance appearance;

  Future<void> _studySettings(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    DashboardSettings initial;
    try {
      initial = DashboardSettings.fromRecords(
          store.readRecords(DashboardSettings.key));
    } catch (_) {
      initial = DashboardSettings.fromRecords(const []);
    }
    final result = await Navigator.of(context).push<DashboardSettings>(
        MaterialPageRoute(
            builder: (_) => DashboardSettingsStudio(initial: initial)));
    if (result == null) return;
    try {
      await store.writeRecords(DashboardSettings.key, result.toRecords());
      messenger.showSnackBar(const SnackBar(
          content: Text('حُفظت إعدادات الدراسة وتظهر في لوحة الطالب')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('تعذر حفظ إعدادات الدراسة: ${describeError(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));

    Widget row(
            IconData icon, String title, String subtitle, VoidCallback onTap) =>
        HorizonListRow(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_left),
            onTap: onTap);

    return Scaffold(
      appBar: AcademyAppBar(title: const Text('التفضيلات')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        row(
            Icons.schedule_outlined,
            'الدراسة والوقت',
            'الهدف اليومي، وأيام الدراسة، وما يظهر في لوحة الطالب',
            () => _studySettings(context)),
        row(
            Icons.palette_outlined,
            'المظهر والألوان',
            'الوضع الليلي، والألوان، وحجم الخط، والتباين',
            () => open(AppearanceScreen(appearance: appearance))),
        row(
            Icons.widgets_outlined,
            'المكونات والأزرار',
            'شكل الأزرار وحجمها، والبطاقات، والكثافة، والشارات، والخط في كل الشاشات',
            () =>
                open(AppearanceScreen(appearance: appearance, initialTab: 3))),
        row(
            Icons.notifications_outlined,
            'الإشعارات والتنبيهات',
            'التذكيرات، وأوقات الهدوء، وقنوات الإرسال',
            () => open(NotificationCenter(store: store))),
        row(
            Icons.lock_outline,
            'قفل التطبيق',
            'البصمة أو الوجه أو رمز قفل الجهاز',
            () => open(AppLockScreen(store: store))),
        row(
            Icons.privacy_tip_outlined,
            'الخصوصية والموافقات',
            'لحساب سحابي: الموافقات، والجلسات، وطلبات البيانات',
            () => open(CloudRequired(
                title: 'الخصوصية والموافقات',
                builder: (_) => const FoundationMySecurityScreen()))),
        row(Icons.translate, 'اللغة والدعم', 'لغة الواجهة ومعلومات الدعم',
            () => open(AppInfoScreen(store: store))),
      ]),
    );
  }
}
