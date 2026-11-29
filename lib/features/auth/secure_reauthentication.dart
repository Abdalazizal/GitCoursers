import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Password-provider reauthentication; Firebase remains the credential authority.
Future<bool> confirmAccountPassword(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null ||
      user.email == null ||
      !user.providerData.any((p) => p.providerId == 'password')) {
    return false;
  }
  String password = '';
  final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('تأكيد هويتك'),
              content: TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (value) => password = value,
                  decoration:
                      const InputDecoration(labelText: 'كلمة المرور الحالية')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('تأكيد'))
              ]));
  try {
    if (accepted != true ||
        password.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != user.uid) {
      return false;
    }
    await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password));
    await user.getIdToken(true);
    return FirebaseAuth.instance.currentUser?.uid == user.uid;
  } finally {
    password = '';
  }
}
