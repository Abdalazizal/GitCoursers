import 'package:flutter/material.dart';

import '../../core/security/app_lock.dart';
import '../../core/storage/local_store.dart';

/// Shows [child] only after the device check when the app lock is enabled:
/// at start, and on return from the background after the chosen delay.
///
/// The lock hides the app; it does not encrypt the data stored on the device.
class AppLockGate extends StatefulWidget {
  const AppLockGate(
      {super.key,
      required this.store,
      required this.child,
      this.authenticator,
      this.clock});
  final LocalStore store;
  final Widget child;
  final DeviceAuthenticator? authenticator;

  /// Test seam for time.
  final DateTime Function()? clock;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late final DeviceAuthenticator _auth =
      widget.authenticator ?? LocalAuthAuthenticator();
  DateTime? _backgroundedAt;
  bool _locked = false, _checking = false, _unsupported = false;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _evaluate(coldStart: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_locked) _backgroundedAt ??= _now();
    } else if (state == AppLifecycleState.resumed) {
      _evaluate(coldStart: false);
    }
  }

  void _evaluate({required bool coldStart}) {
    final settings = AppLockSettings.read(widget.store);
    final lock = AppLockSettings.shouldLock(
        settings: settings,
        coldStart: coldStart,
        backgroundedAt: _backgroundedAt,
        now: _now());
    _backgroundedAt = null;
    if (!lock || _locked) return;
    setState(() => _locked = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_checking || !mounted) return;
    setState(() => _checking = true);
    try {
      final support = await _auth.support();
      if (!mounted) return;
      if (!support.supported) {
        setState(() => _unsupported = true);
        return;
      }
      final ok =
          await _auth.authenticate('تحقق من هويتك لفتح أكاديمية الآفاق الذكية');
      if (mounted && ok) setState(() => _locked = false);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// Settings restored onto a device without any screen lock cannot be
  /// satisfied; the user continues and the lock is turned off on this device.
  Future<void> _continueWithoutLock() async {
    await const AppLockSettings().save(widget.store);
    if (mounted) {
      setState(() {
        _locked = false;
        _unsupported = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.lock_outline,
                    size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text('التطبيق مقفل', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                    _unsupported
                        ? 'لا يتوفر على هذا الجهاز قفل شاشة أو بصمة أو وجه للتحقق. ربما نُقلت الإعدادات من جهاز آخر.'
                        : 'استخدم البصمة أو الوجه أو رمز قفل الجهاز للمتابعة.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                if (_unsupported)
                  OutlinedButton(
                      onPressed: _continueWithoutLock,
                      child: const Text('المتابعة وإيقاف القفل على هذا الجهاز'))
                else
                  FilledButton.icon(
                      onPressed: _checking ? null : _unlock,
                      icon: const Icon(Icons.fingerprint),
                      label: const Text('فتح القفل')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
