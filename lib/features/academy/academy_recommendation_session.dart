import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_recommendation_student_cloud.dart';

abstract class AcademyRecommendationSession<T extends StatefulWidget>
    extends State<T> {
  String get institutionId;
  final uid = FirebaseAuth.instance.currentUser?.uid;
  bool invalid = false, busy = false;
  String? error;
  StreamSubscription<User?>? _sub;
  bool get same =>
      !invalid && uid != null && FirebaseAuth.instance.currentUser?.uid == uid;
  AcademyRecommendationStudentCloud get cloud =>
      AcademyRecommendationStudentCloud(institutionId, uid!);
  void clearData();
  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != uid) {
        setState(() {
          invalid = true;
          clearData();
          error = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || !same) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted && same) {
        setState(() {
          clearData();
          error = 'تعذر تنفيذ العملية أو تغيرت البيانات؛ أعد التحميل.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String message) async {
    if (!same || busy) return false;
    final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد'),
                content: Text(message),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    return mounted && same && result == true;
  }
}
