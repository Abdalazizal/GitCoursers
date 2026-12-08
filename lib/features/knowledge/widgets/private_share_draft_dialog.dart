import '../../../app/widgets/horizon_flow.dart';
import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_collaboration_client.dart';
import '../../../core/knowledge/knowledge_private_share_draft.dart';
import '../../../core/knowledge/knowledge_shared_revision.dart';
import 'document_preview_panel.dart';

/// A private copy, not a published collaboration revision. All writes are CAS.
class PrivateShareDraftDialog extends StatefulWidget {
  const PrivateShareDraftDialog(
      {super.key,
      required this.client,
      required this.id,
      required this.base,
      required this.title,
      required this.markdown,
      required this.guard});
  final KnowledgeCollaborationClient client;
  final String id, title, markdown;
  final KnowledgeSharedRevision base;
  final bool Function() guard;
  @override
  State<PrivateShareDraftDialog> createState() => _DraftState();
}

class _DraftState extends State<PrivateShareDraftDialog> {
  KnowledgePrivateDraftState? state;
  bool busy = true, preview = false;
  String message = '';
  bool get active => mounted && widget.guard() && widget.client.sameAccount;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!active) return;
    setState(() {
      busy = true;
      state = null;
      message = '';
      preview = false;
    });
    try {
      final next = await widget.client.readPrivateDraft(widget.id);
      if (active) setState(() => state = next);
    } catch (_) {
      if (active) {
        setState(
            () => message = 'تعذر قراءة المسودة. تحقق من الصلاحية والاتصال.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _write(bool remove) async {
    final before = state;
    if (!active || busy || before == null) return;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(remove ? 'حذف المسودة الخاصة؟' : 'حفظ نسخة خاصة؟'),
                content: Text(remove
                    ? 'سيُحذف محتوى المسودة من سجلها الحالي، دون حذف المستند المنشور.'
                    : 'ستُحفظ نسخة في قاعدة البيانات باسم حسابك. ليست مشفرة من طرف إلى طرف، وقد تبقى في النسخ الاحتياطية. لن تُنشر للمشاركين. ستستبدل المسودة الخاصة السابقة بعد التحقق من مراجعتها.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (!active || busy || confirm != true || state != before) return;
    setState(() => busy = true);
    try {
      final result = remove
          ? await widget.client.deletePrivateDraft(widget.id, before.version)
          : await widget.client.savePrivateDraft(widget.id, before.version,
              widget.base.revision, widget.title, widget.markdown);
      if (!active) return;
      // Re-read to obtain the authoritative base and latest permission.
      final next = await widget.client.readPrivateDraft(widget.id);
      if (active) {
        setState(() {
          state = next;
          preview = false;
          message = next.version == result.version
              ? (remove
                  ? 'حُذفت المسودة الخاصة.'
                  : 'حُفظت المسودة الخاصة دون نشر.')
              : 'تغيرت المسودة بعد العملية؛ راجع النسخة الجديدة.';
        });
      }
    } catch (_) {
      if (active) {
        setState(() {
          state = null;
          preview = false;
          message =
              'لم تُؤكد نتيجة العملية أو تغيرت المراجعة. أعد القراءة قبل المحاولة.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _restore() async {
    final before = state;
    if (!active || busy || before?.draft == null || before?.base == null) {
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('استرجاع المسودة إلى المحرر؟'),
                content: const Text(
                    'سيتم استبدال النص المفتوح في المحرر فقط. لن تُنشر المسودة. إذا تغير المستند السحابي، يجب حل التعارض قبل الحفظ.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('استرجاع'))
                ]));
    if (!active || busy || ok != true || state != before) return;
    setState(() => busy = true);
    try {
      final fresh = await widget.client.readPrivateDraft(widget.id);
      if (!active) return;
      if (fresh.version != before!.version ||
          fresh.base == null ||
          fresh.draft == null) {
        setState(() {
          state = fresh;
          message = 'تغيرت المسودة أو لم تعد المراجعة الأساسية متاحة.';
        });
        return;
      }
      if (!mounted) return;
      Navigator.pop(context, fresh);
    } catch (_) {
      if (active) setState(() => message = 'تعذر تأكيد صلاحية الاسترجاع.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = state?.draft;
    return AlertDialog(
        title: const Text('المسودة الخاصة السحابية'),
        content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Text(
                      'نسخة خاصة بحسابك؛ لا تغير المراجعة المنشورة. تحفظ المسودات الجديدة أيضًا نسخة من الأساس للمقارنة عند تقليص سجل المراجعات. يلزم الاتصال وصلاحية التحرير.'),
                  if (busy) const LinearProgressIndicator(),
                  if (message.isNotEmpty) Text(message),
                  if (state != null)
                    Card(
                        child: Padding(
                            padding: KnowledgeEditorDesign.padding(context, 12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('مراجعة المسودة: ${state!.version}'),
                                  if (draft == null)
                                    const Text('لا توجد مسودة محفوظة.')
                                  else ...[
                                    Text(draft.title.isEmpty
                                        ? 'دون عنوان'
                                        : draft.title),
                                    Text(
                                        'أساس ${draft.baseRevision} • السحابة ${state!.current?.revision ?? 0}'),
                                    Text(
                                        'آخر حفظ: ${DateTime.fromMillisecondsSinceEpoch(draft.updatedAtMs, isUtc: true).toLocal()}'),
                                    if (state!.base == null)
                                      const Text(
                                          'لا تتوفر نسخة موثوقة من الأساس لهذه المسودة القديمة. الاسترجاع الآلي غير متاح؛ يمكنك مراجعة النص دون نشره.'),
                                    SwitchListTile(
                                        title: const Text('معاينة المسودة'),
                                        value: preview,
                                        onChanged: busy
                                            ? null
                                            : (v) =>
                                                setState(() => preview = v)),
                                    if (preview)
                                      DocumentPreviewPanel(
                                          source: draft.markdown)
                                  ]
                                ]))),
                  HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: busy ? null : _load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة القراءة')),
                    FilledButton.icon(
                        onPressed:
                            busy || state == null ? null : () => _write(false),
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('حفظ النص المفتوح')),
                    OutlinedButton.icon(
                        onPressed: busy || draft == null || state?.base == null
                            ? null
                            : _restore,
                        icon: const Icon(Icons.restore),
                        label: const Text('استرجاع للمحرر')),
                    OutlinedButton.icon(
                        onPressed:
                            busy || draft == null ? null : () => _write(true),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('حذف المسودة'))
                  ])
                ]))),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('إغلاق'))
        ]);
  }
}
