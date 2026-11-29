import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'knowledge_account_fence.dart';
import 'package:flutter/material.dart';
import 'document_tools_dialog.dart';

/// Uses the same controller as ordinary typing. No bypass of autosave or versioning.
Future<void> openDocumentTools(
    BuildContext context, TextEditingController controller,
    {required bool Function() canRead,
    required bool Function() canEdit,
    required int limit,
    FocusNode? focus}) async {
  if (!canRead()) return;
  final original = controller.text;
  final uid =
      Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
  final result = await showDialog<DocumentToolsResult>(
      context: context,
      builder: (_) => KnowledgeAccountFence(
          account: uid,
          child: DocumentToolsDialog(
              source: original, editable: canEdit(), limit: limit)));
  if (!context.mounted ||
      result == null ||
      !canRead() ||
      (Firebase.apps.isNotEmpty &&
          FirebaseAuth.instance.currentUser?.uid != uid) ||
      controller.text != original) {
    return;
  }
  if (result.text != original && !canEdit()) return;
  controller.value =
      TextEditingValue(text: result.text, selection: result.selection);
  focus?.requestFocus();
}
