import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

/// A modal can outlive its originating screen. Subscribe once, and invalidate
/// permanently even if the original account returns while the modal is open.
class KnowledgeAccountFence extends StatefulWidget {
  const KnowledgeAccountFence(
      {super.key, required this.account, required this.child});
  final String? account;
  final Widget child;
  @override
  State<KnowledgeAccountFence> createState() => _KnowledgeAccountFenceState();
}

class _KnowledgeAccountFenceState extends State<KnowledgeAccountFence> {
  bool invalid = false;
  StreamSubscription<User?>? subscription;
  void invalidate() {
    if (mounted && !invalid) setState(() => invalid = true);
  }

  @override
  void initState() {
    super.initState();
    if (Firebase.apps.isEmpty) {
      invalid = widget.account != null;
      return;
    }
    invalid = FirebaseAuth.instance.currentUser?.uid != widget.account;
    subscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user?.uid != widget.account) invalidate();
    }, onError: (Object _) => invalidate());
  }

  @override
  void didUpdateWidget(covariant KnowledgeAccountFence old) {
    super.didUpdateWidget(old);
    if (old.account != widget.account) invalid = true;
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isNotEmpty &&
        FirebaseAuth.instance.currentUser?.uid != widget.account) {
      invalid = true;
    }
    if (invalid) {
      return AlertDialog(
          title: const Text('تغير الحساب'),
          content: const Text('أغلق هذه النافذة وأعد فتحها بالحساب الصحيح.'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إغلاق'))
          ]);
    }
    return widget.child;
  }
}
