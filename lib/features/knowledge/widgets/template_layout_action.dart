import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'knowledge_account_fence.dart';
import 'template_layout_dialog.dart';

Future<void> openTemplateLayout(
    BuildContext context, TextEditingController controller,
    {required bool Function() canEdit, required int limit}) async {
  if (!canEdit()) return;
  final original = controller.text,
      uid =
          Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
  final next = await showDialog<String>(
      context: context,
      builder: (_) => KnowledgeAccountFence(
          account: uid,
          child: TemplateLayoutDialog(
              source: original, limit: limit, account: uid)));
  if (next == null ||
      !context.mounted ||
      !canEdit() ||
      controller.text != original ||
      next.length > limit ||
      (Firebase.apps.isNotEmpty &&
          FirebaseAuth.instance.currentUser?.uid != uid)) {
    return;
  }
  controller.value = TextEditingValue(
      text: next, selection: TextSelection.collapsed(offset: next.length));
}
