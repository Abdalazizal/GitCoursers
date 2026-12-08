import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/security/app_lock.dart';
import '../../core/storage/local_store.dart';

/// Which menu entry opened the screen.
enum AppLockFocus { fingerprint, face, general }

/// App lock settings: lock the app behind the device's fingerprint, face or
/// screen-lock check. Turning the lock on or off requires passing the check.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen(
      {super.key,
      required this.store,
      this.focus = AppLockFocus.general,
      this.authenticator,
      this.webOverride});
  final LocalStore store;
  final AppLockFocus focus;
  final DeviceAuthenticator? authenticator;

  /// Test seam; defaults to `kIsWeb`.
  final bool? webOverride;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  late final DeviceAuthenticator _auth =
      widget.authenticator ?? LocalAuthAuthenticator();
  late AppLockSettings _settings = AppLockSettings.read(widget.store);
  DeviceAuthSupport? _support;
  String? _message;
  bool _busy = false;

  bool get _web => widget.webOverride ?? kIsWeb;

  @override
  void initState() {
    super.initState();
    if (!_web) {
      _auth.support().then((s) {
        if (mounted) setState(() => _support = s);
      });
    }
  }

  Future<void> _change(AppLockSettings next, {required bool needsCheck}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (needsCheck &&
          !await _auth.authenticate(next.enabled
              ? 'تحقق من هويتك لتفعيل قفل التطبيق'
              : 'تحقق من هويتك لإيقاف قفل التطبيق')) {
        if (mounted) {
          setState(() => _message = 'لم يكتمل التحقق؛ لم يتغير شيء.');
        }
        return;
      }
      await next.save(widget.store);
      if (mounted) {
        setState(() {
          _settings = next;
          _message = next.enabled
              ? 'فُعّل القفل. سيُطلب التحقق عند فتح التطبيق.'
              : 'أُوقف القفل.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر حفظ الإعداد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _focusNote(DeviceAuthSupport s) => switch (widget.focus) {
        AppLockFocus.fingerprint => s.fingerprint
            ? 'البصمة مسجلة على هذا الجهاز ويمكن استخدامها.'
            : 'لا توجد بصمة مسجلة على هذا الجهاز. سجّلها من إعدادات الجهاز، أو استخدم رمز القفل.',
        AppLockFocus.face => s.face
            ? 'التعرف على الوجه متاح على هذا الجهاز.'
            : 'التعرف على الوجه غير متاح على هذا الجهاز. يمكن استخدام البصمة أو رمز القفل.',
        AppLockFocus.general => [
            if (s.fingerprint) 'البصمة',
            if (s.face) 'الوجه',
            if (s.other) 'قياس حيوي آخر',
            'رمز قفل الجهاز',
          ].join('، '),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final support = _support;
    return Scaffold(
      appBar: AcademyAppBar(
          title: Text(switch (widget.focus) {
        AppLockFocus.fingerprint => 'البصمة',
        AppLockFocus.face => 'الوجه',
        AppLockFocus.general => 'قفل التطبيق',
      })),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'يقفل التطبيق خلف تحقق الجهاز: البصمة أو الوجه، مع رمز قفل الجهاز بديلًا. '
            'القفل يمنع فتح التطبيق دون تحقق، ولا يشفّر البيانات المخزنة. الإعداد محلي على هذا الجهاز ولا يُزامن.'),
        const SizedBox(height: 12),
        if (_web)
          const HorizonListRow(
              leading: Icon(Icons.web_asset_off_outlined),
              title: Text('غير متاح في نسخة الويب'),
              subtitle: Text(
                  'المتصفح لا يتيح بصمة الجهاز أو وجهه للتطبيق. استخدم تطبيق أندرويد.'))
        else if (support == null)
          const LinearProgressIndicator()
        else if (!support.supported)
          const HorizonListRow(
              leading: Icon(Icons.no_encryption_outlined),
              title: Text('لا يوجد قفل شاشة على هذا الجهاز'),
              subtitle: Text(
                  'فعّل رمز قفل أو بصمة أو وجهًا من إعدادات الجهاز أولًا.'))
        else ...[
          HorizonListRow(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('المتاح على هذا الجهاز'),
              subtitle: Text(_focusNote(support))),
          SwitchListTile(
              title: const Text('قفل التطبيق'),
              subtitle: const Text('يتطلب تغيير هذا الإعداد اجتياز التحقق'),
              value: _settings.enabled,
              onChanged: _busy
                  ? null
                  : (v) => _change(_settings.copyWith(enabled: v),
                      needsCheck: true)),
          ListTile(
            title: const Text('متى يُطلب التحقق مجددًا'),
            trailing: AcademyDropdown<int>(
                value: _settings.lockAfterSeconds,
                items: [
                  for (final e in AppLockSettings.delays.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value))
                ],
                onChanged: _busy || !_settings.enabled
                    ? null
                    : (v) => _change(
                        _settings.copyWith(lockAfterSeconds: v ?? 0),
                        needsCheck: false)),
          ),
        ],
        if (_message != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_message!, style: theme.textTheme.bodyMedium)),
      ]),
    );
  }
}
