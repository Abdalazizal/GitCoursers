import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';

/// Shared account guard for institution settings screens. All authorization is server-side.
abstract class FoundationInstitutionAdminState<T extends StatefulWidget>
    extends State<T> {
  final institution = TextEditingController();
  final uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  bool invalid = false, busy = false;
  String? message;
  bool get same =>
      !invalid && uid != null && FirebaseAuth.instance.currentUser?.uid == uid;
  void clearData();
  @override
  void initState() {
    super.initState();
    _subscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != uid) {
        setState(() {
          invalid = true;
          institution.clear();
          clearData();
          message = null;
        });
      }
    }, onError: (Object _) {
      if (mounted) {
        setState(() {
          invalid = true;
          institution.clear();
          clearData();
          message = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    institution.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> call(String name, Map<String, dynamic> data,
      {Duration timeout = const Duration(seconds: 120)}) async {
    await ensureAcademyAppCheck();
    if (!same) throw StateError('account');
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name, options: HttpsCallableOptions(timeout: timeout))
        .call(data);
    if (!same || !mounted) throw StateError('account');
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || !same) return;
    if (institution.text.trim().isEmpty) {
      setState(() => message = 'أدخل معرف المؤسسة أولًا.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } on FirebaseFunctionsException catch (e) {
      if (mounted && same) {
        setState(
            () => message = 'تعذر الإجراء (${e.code}): ${e.message ?? ''}');
      }
    } catch (_) {
      if (mounted && same) {
        setState(() =>
            message = 'تعذر الإجراء؛ أعد تحميل البيانات وتحقق من الصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget institutionField() => TextField(
      inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
      controller: institution,
      enabled: !busy,
      decoration: const InputDecoration(labelText: 'معرف المؤسسة'),
      onChanged: (_) => setState(() {
            clearData();
            message = null;
          }));
  Future<String?> reasonDialog(String title, String explanation) async {
    if (!same || busy) return null;
    String reason = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(explanation),
                  TextField(
                      maxLength: 500,
                      onChanged: (v) => reason = v,
                      decoration: const InputDecoration(
                          labelText: 'السبب (12 حرفًا على الأقل)'))
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (!mounted || !same || ok != true) return null;
    if (reason.trim().length < 12) {
      setState(() => message = 'السبب يجب ألا يقل عن 12 حرفًا.');
      return null;
    }
    return reason.trim();
  }
}
