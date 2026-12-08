import '../../app/widgets/academy_app_bar.dart';
import '../../core/security/session_bound_callable.dart';
import '../auth/secure_reauthentication.dart';
import 'dart:math';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';

/// Device inventory is not a list of authenticated sessions or trusted devices.
class FoundationIdentityScreen extends StatefulWidget {
  const FoundationIdentityScreen({super.key});
  @override
  State<FoundationIdentityScreen> createState() =>
      _FoundationIdentityScreenState();
}

class _FoundationIdentityScreenState extends State<FoundationIdentityScreen> {
  Map<String, dynamic>? _status;
  bool _busy = false;
  String? _error;
  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      final status = await _call('foundationIdentityStatus', {});
      if (mounted) setState(() => _status = status);
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() => _error = e.message == 'foundation_recent_auth_required'
            ? 'أعد تسجيل الدخول ثم حاول مجددًا.'
            : e.message == 'foundation_verified_email_required'
                ? 'وثّق بريدك الإلكتروني أولًا.'
                : 'تعذر تنفيذ العملية الأمنية.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر الاتصال أو تنفيذ العملية.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    String label = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إضافة جهاز إلى السجل'),
                content: TextField(
                    maxLength: 80,
                    onChanged: (v) => label = v,
                    decoration: const InputDecoration(labelText: 'اسم الجهاز')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إضافة'))
                ]));
    if (ok != true || !mounted || label.trim().isEmpty) return;
    final random = Random.secure();
    final id = List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    await _run(() async {
      if (!await confirmAccountPassword(context)) return;
      await _call('foundationRegisterDevice', {
        'id': id,
        'label': label.trim(),
        'platform': kIsWeb
            ? 'web'
            : defaultTargetPlatform.name.toLowerCase() == 'fuchsia'
                ? 'other'
                : defaultTargetPlatform.name.toLowerCase()
      });
    });
  }

  Future<void> _remove(String id) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إزالة الجهاز من السجل'),
                content: const Text(
                    'لا يؤدي هذا الإجراء إلى إبطال جلسة تسجيل الدخول.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إزالة'))
                ]));
    if (ok == true && mounted) {
      await _run(() async {
        if (!await confirmAccountPassword(context)) return;
        await _call('foundationRemoveDevice', {'id': id});
      });
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('الهوية والأجهزة'), actions: [
              IconButton(
                  tooltip: 'تحديث',
                  onPressed: _busy ? null : () => _run(() async {}),
                  icon: const Icon(Icons.refresh))
            ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (_status != null) ...[
                Card(
                    child: ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: const Text('توثيق البريد الإلكتروني'),
                        subtitle: Text(_status!['emailVerified'] == true
                            ? 'موثق'
                            : 'غير موثق'))),
                if (_status!['emailVerified'] != true)
                  OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                                final user = FirebaseAuth.instance.currentUser;
                                if (user == null) {
                                  throw StateError('signed out');
                                }
                                await user.sendEmailVerification();
                              }),
                      child: const Text('إرسال رسالة التحقق')),
                OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final user = FirebaseAuth.instance.currentUser;
                              if (user == null) throw StateError('signed out');
                              await user.reload();
                              await FirebaseAuth.instance.currentUser
                                  ?.getIdToken(true);
                            }),
                    child: const Text('تحديث حالة التحقق')),
                Card(
                    child: ListTile(
                        title: const Text('عوامل المصادقة المسجلة'),
                        subtitle: Text(
                            '${(_status!['factors'] as List? ?? []).length} عامل مسجل — العرض فقط'))),
                const Text(
                    'سجل الأجهزة المسجلة يدويًا، وليس الجلسات النشطة أو الأجهزة الموثوقة.'),
                for (final item in (_status!['devices'] as List? ?? []))
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.devices),
                          title: Text(item['label'].toString()),
                          subtitle: Text(item['platform'].toString()),
                          trailing: IconButton(
                              tooltip: 'إزالة',
                              onPressed: _busy
                                  ? null
                                  : () => _remove(item['id'].toString()),
                              icon: const Icon(Icons.delete_outline)))),
                FilledButton.icon(
                    onPressed: _busy ? null : _register,
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة جهاز إلى السجل')),
              ],
            ]),
          )));
}
