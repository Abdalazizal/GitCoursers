import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'inbox/learning_inbox_client.dart';
import 'inbox/learning_delivery_settings_client.dart';
import 'inbox/learning_delivery_preferences_model.dart';
import 'inbox/learning_delivery_preferences_card.dart';
import 'inbox/learning_delivery_devices_card.dart';
import 'widgets/academy_program_visual_identity.dart';

class AcademyLearningDeliverySettingsScreen extends StatelessWidget {
  const AcademyLearningDeliverySettingsScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تفضيلات التنبيهات',
      builder: (_) => _AcademyLearningDeliverySettingsScreenBody());
}

class _AcademyLearningDeliverySettingsScreenBody extends StatefulWidget {
  const _AcademyLearningDeliverySettingsScreenBody();

  @override
  State<_AcademyLearningDeliverySettingsScreenBody> createState() =>
      _SettingsState();
}

class _SettingsState extends State<_AcademyLearningDeliverySettingsScreenBody> {
  LearningDeliverySettingsClient? _client;
  LearningDeliveryPreferences? _preferences;
  List<LearningDeliveryDevice> _devices = [];
  StreamSubscription<User?>? _auth;
  StreamSubscription<String>? _refresh;
  String? _error, _deviceId;
  bool _busy = false, _invalid = false, _push = false, _email = false;
  bool get _active => mounted && !_invalid && _client?.session.current == true;
  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _invalid = true;
      return;
    }
    _client = LearningDeliverySettingsClient(LearningInboxClient(uid));
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != uid) {
        _refresh?.cancel();
        setState(() {
          _invalid = true;
          _preferences = null;
          _devices = [];
          _error = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    _auth?.cancel();
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy || !_active) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (_) {
      if (_active) {
        setState(
            () => _error = 'تعذر إتمام العملية؛ حدّث الإعدادات وحاول مجددًا.');
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  void _apply(LearningDeliveryPreferences p) {
    if (_active) {
      setState(() {
        _preferences = p;
        _push = p.push;
        _email = p.email;
      });
    }
  }

  Future<void> _load() async => _run(() async {
        _apply(await _client!.preferences());
        final devices = await _client!.devices();
        if (_active) setState(() => _devices = devices);
      });
  Future<void> _save() async => _run(() async {
        final p = await _client!
            .save(revision: _preferences!.revision, push: _push, email: _email);
        _apply(p);
        if (!p.push) {
          await _refresh?.cancel();
          _refresh = null;
        }
      });
  Future<void> _register() async => _run(() async {
        final id = await _client!.registerCurrent();
        if (!_active) return;
        _deviceId = id;
        final devices = await _client!.devices();
        if (_active) setState(() => _devices = devices);
        _refresh ??= FirebaseMessaging.instance.onTokenRefresh.listen((token) {
          if (_active && _preferences?.push == true && !_busy) {
            _run(() async {
              final prev = _deviceId;
              final next = await _client!.registerToken(token);
              if (prev != null && prev != next) await _client!.unregister(prev);
              _deviceId = next;
              final devices = await _client!.devices();
              if (_active) setState(() => _devices = devices);
            });
          }
        });
      });
  Future<void> _remove(String id) async {
    if (_busy || !_active) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('إزالة الجهاز'),
                content: const Text(
                    'سيتوقف إرسال التنبيهات التعليمية وتنبيهات التقويم لهذا الجهاز.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('تأكيد'))
                ]));
    if (yes != true || !_active) return;
    await _run(() async {
      await _refresh?.cancel();
      _refresh = null;
      await _client!.remove(id);
      final devices = await _client!.devices();
      if (_active) setState(() => _devices = devices);
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
          child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('تفضيلات التنبيهات'),
                  actions: [
                    IconButton(
                        onPressed: _busy || _invalid ? null : _load,
                        icon: const Icon(Icons.refresh),
                        tooltip: 'تحديث')
                  ]),
              body: _invalid
                  ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
                  : DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: AcademyProgramVisualIdentity.backgroundFor(
                              Theme.of(context))),
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (_busy) const LinearProgressIndicator(),
                            if (_error != null)
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(_error!))),
                            if (_preferences != null) ...[
                              LearningDeliveryPreferencesCard(
                                  current: _preferences!,
                                  push: _push,
                                  email: _email,
                                  busy: _busy,
                                  onPush: (v) => setState(() => _push = v),
                                  onEmail: (v) => setState(() => _email = v),
                                  onSave: _save),
                              LearningDeliveryDevicesCard(
                                  items: _devices,
                                  enabled: _preferences!.push &&
                                      _preferences!.pushAllowed,
                                  busy: _busy,
                                  onRegister: _register,
                                  onRemove: _remove),
                              const Text(
                                  'تغيير الموافقات لا يحذف التنبيهات الداخلية ولا يعيد إرسال الإشعارات القديمة تلقائيًا.')
                            ]
                          ])))));
}
