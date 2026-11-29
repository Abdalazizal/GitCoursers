import 'package:flutter/material.dart';
import '../../../core/knowledge/local_share_draft/vault.dart';
import '../../../core/knowledge/local_share_draft/cipher.dart';
import 'document_preview_panel.dart';

class LocalShareDraftDialog extends StatefulWidget {
  const LocalShareDraftDialog(
      {super.key,
      required this.vault,
      required this.share,
      required this.guard,
      required this.existing});
  final LocalShareDraftVault vault;
  final String share;
  final bool Function() guard;
  final String? existing;
  @override
  State<LocalShareDraftDialog> createState() => _LocalDraftState();
}

class _LocalDraftState extends State<LocalShareDraftDialog> {
  final password = TextEditingController();
  bool busy = false;
  String? error;
  LocalShareDraftSession? unlocked;
  @override
  void dispose() {
    password.clear();
    password.dispose();
    super.dispose();
  }

  Future<void> unlock() async {
    if (busy || !widget.guard()) return;
    setState(() => busy = true);
    try {
      final cipher = await LocalShareDraftCipher.derive(
          password.text, widget.vault.uid, widget.share,
          existing: widget.existing);
      final snapshot =
          widget.existing == null ? null : await cipher.open(widget.existing!);
      if (!mounted || !widget.guard()) return;
      password.clear();
      final session = LocalShareDraftSession(
          widget.vault, widget.share, cipher, widget.existing, snapshot);
      if (snapshot == null) {
        Navigator.pop(context, session);
        return;
      }
      setState(() => unlocked = session);
    } catch (_) {
      if (mounted && widget.guard()) {
        setState(() => error =
            'تعذر فتح المسودة أو اشتقاق المفتاح؛ تحقق من كلمة المرور والحجم.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف النسخة المحلية المشفرة؟'),
                content: const Text(
                    'لن يحذف هذا المستند أو المسودة السحابية. لا يمكن التراجع عن حذف النسخة المحلية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (ok != true || !mounted || !widget.guard()) return;
    setState(() => busy = true);
    try {
      await widget.vault
          .replace(widget.share, widget.existing, null, widget.guard);
      if (mounted && widget.guard()) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تغيرت المسودة أو الحساب؛ أعد فتح النافذة.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = unlocked?.snapshot;
    return AlertDialog(
        title: const Text('مسودة مشفرة على هذا الجهاز'),
        content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Text(
                      'تُشفّر النسخة محليًا بكلمة مرور تختارها. لا تُرسل إلى السحابة، ولا تُخزن كلمة المرور. لا يعمل الحفظ بعد إغلاق التطبيق، لكن يمكن استرجاع النسخة المحفوظة بعد فتحه والتحقق من صلاحية التحرير. فقدان كلمة المرور يعني فقدان القدرة على فتح النسخة.'),
                  if (draft == null)
                    TextField(
                        controller: password,
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        maxLength: 128,
                        decoration: const InputDecoration(
                            labelText: 'كلمة مرور المسودة (12–128 حرفًا)')),
                  if (draft != null) ...[
                    Text('مراجعة الأساس: ${draft.baseRevision}'),
                    Text(draft.title,
                        style: Theme.of(context).textTheme.titleMedium),
                    DocumentPreviewPanel(source: draft.markdown),
                    const Text(
                        'استعادة هذه النسخة لا تنشرها؛ إذا تغيرت المراجعة سيُطلب حل التعارض.')
                  ],
                  if (busy) const LinearProgressIndicator(),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                ]))),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('إلغاء')),
          if (widget.existing != null)
            TextButton(
                onPressed: busy ? null : remove,
                child: const Text('حذف النسخة المحلية')),
          FilledButton(
              onPressed: busy
                  ? null
                  : draft != null
                      ? () => Navigator.pop(context, unlocked)
                      : unlock,
              child: Text(draft != null
                  ? 'استعادة وتفعيل الحفظ'
                  : widget.existing == null
                      ? 'تفعيل الحفظ المشفر'
                      : 'فتح ومعاينة'))
        ]);
  }
}
