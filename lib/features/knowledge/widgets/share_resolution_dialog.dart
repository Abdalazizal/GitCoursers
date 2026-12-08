import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../../core/knowledge/knowledge_collaboration_client.dart';
import '../../../core/knowledge/knowledge_share_resolution_plan.dart';
import '../../../core/knowledge/knowledge_share_resolution_request.dart';
import 'share_resolution_conflict_card.dart';
import '../../../core/knowledge/editor/share_resolution_selection.dart';
import 'knowledge_account_fence.dart';
import 'knowledge_editor_design.dart';

/// This dialog never saves a partial choice or modifies a local controller.
/// A complete server-generated preview and exact approval are mandatory.
class ShareResolutionDialog extends StatefulWidget {
  const ShareResolutionDialog(
      {super.key,
      required this.client,
      required this.request,
      required this.guard});
  final KnowledgeCollaborationClient client;
  final KnowledgeShareResolutionRequest request;
  final bool Function() guard;
  @override
  State<ShareResolutionDialog> createState() => _ShareResolutionState();
}

class _ShareResolutionState extends State<ShareResolutionDialog> {
  KnowledgeShareResolutionPlan? plan;
  final choices = <String, String>{};
  bool busy = false, invalid = false, showResult = false;
  int page = 0;
  String filter = 'all';
  String? error;
  bool get active =>
      mounted && !invalid && widget.guard() && widget.client.sameAccount;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (active) _load();
    });
  }

  void _fail(Object e) {
    if (!mounted) return;
    final code = e is FirebaseFunctionsException ? e.code : '';
    setState(() {
      invalid = !widget.guard() ||
          !widget.client.sameAccount ||
          const ['permission-denied', 'unauthenticated', 'not-found', 'aborted']
              .contains(code);
      error = invalid
          ? 'تغيرت المراجعة أو الصلاحية؛ أغلق النافذة وحدّث المستند.'
          : 'تعذر تأكيد العملية. حدّث المستند قبل أي محاولة جديدة.';
      showResult = false;
      plan = null;
    });
  }

  Future<void> _load() async {
    if (!active || busy) return;
    setState(() {
      busy = true;
      error = null;
      showResult = false;
    });
    final selected = Map<String, String>.from(choices);
    try {
      final next = await widget.client.planResolution(widget.request, selected);
      if (active) {
        setState(() {
          plan = next;
          showResult = next.ready;
          page = 0;
        });
      }
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _choose(String key, String value) {
    if (!active || busy) return;
    setState(() {
      choices[key] = value;
      showResult = false;
    });
  }

  Future<void> _batch(String side) async {
    final p = plan;
    if (!active || busy || p == null) return;
    final missing = p.conflicts.where((r) => !choices.containsKey(r.id)).length;
    if (missing == 0) return;
    final before = Map<String, String>.from(choices);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: widget.client.uid,
            child: AlertDialog(
                title: const Text('اختيار جماعي للتعارضات المتبقية؟'),
                content: Text(
                    'سيُختار ${ShareResolutionConflictCard.labels[side]} لـ $missing تعارضًا غير محسوم. لن تتغير الاختيارات السابقة ولن يُحفظ المستند. راجع المعاينة النهائية من الخادم.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تطبيق الاختيار'))
                ])));
    if (!active ||
        busy ||
        ok != true ||
        plan != p ||
        choices.length != before.length ||
        before.entries.any((e) => choices[e.key] != e.value)) {
      return;
    }
    final next =
        ShareResolutionSelection.chooseMissing(p.conflicts, before, side);
    setState(() {
      choices
        ..clear()
        ..addAll(next);
      showResult = false;
      filter = 'all';
      page = 0;
    });
  }

  Future<void> _commit() async {
    final p = plan;
    if (!active ||
        busy ||
        p == null ||
        !p.ready ||
        !showResult ||
        p.conflicts.any((r) => choices[r.id] != r.choice)) {
      return;
    }
    setState(() => busy = true);
    try {
      final saved = await widget.client.commitResolution(
          widget.request, Map<String, String>.from(choices), p,
          guard: () => active);
      if (!active) return;
      if (saved.title != p.title ||
          saved.markdown != p.markdown ||
          saved.revision < widget.request.current.revision ||
          saved.revision > widget.request.current.revision + 1) {
        throw const FormatException('Unexpected result');
      }
      if (!mounted) return;
      Navigator.pop(context, saved);
    } catch (e) {
      _fail(e);
      if (mounted) {
        setState(() => invalid = true);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = plan,
        rows = p?.conflicts ?? const <ShareResolutionConflict>[],
        count = rows.where((r) => choices.containsKey(r.id)).length,
        allChosen = count == rows.length;
    final filtered = ShareResolutionSelection.filtered(rows, choices, filter),
        pages = filtered.isEmpty ? 1 : (filtered.length + 7) ~/ 8,
        index = page.clamp(0, pages - 1).toInt();
    return PopScope(
        canPop: !busy,
        child: AlertDialog(
            title: const Text('استوديو حل التعارضات'),
            content: SizedBox(
                width: 860,
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Text(
                          'الأساس ${widget.request.base.revision} • السحابة ${widget.request.current.revision}'),
                      const Text(
                          'اختر نتيجة كل تعارض. تُدمج التغييرات المستقلة في الخادم دون استبدال المستند كاملًا.'),
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Text(error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      if (p != null && !invalid) ...[
                        const SizedBox(height: 8),
                        Text('التعارضات المحسومة: $count / ${rows.length}'),
                        LinearProgressIndicator(
                            value: rows.isEmpty ? 1 : count / rows.length),
                        if (rows.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                  'لا تعارضات تحتاج إلى اختيار يدوي. راجع النتيجة.')),
                        if (rows.isNotEmpty) ...[
                          Wrap(spacing: 6, runSpacing: 4, children: [
                            for (final entry in const {
                              'all': 'الكل',
                              'unresolved': 'غير محسومة',
                              'resolved': 'محسومة',
                              'title': 'العنوان',
                              'body': 'المحتوى'
                            }.entries)
                              ChoiceChip(
                                  label: Text(entry.value),
                                  selected: filter == entry.key,
                                  onSelected: busy
                                      ? null
                                      : (_) => setState(() {
                                            filter = entry.key;
                                            page = 0;
                                          }))
                          ]),
                          if (!allChosen)
                            HorizonFlow(spacing: 6, runSpacing: 4, children: [
                              for (final side
                                  in ShareResolutionConflictCard.labels.keys)
                                OutlinedButton(
                                    onPressed: busy ? null : () => _batch(side),
                                    child: Text(
                                        'المتبقي: ${ShareResolutionConflictCard.labels[side]}'))
                            ]),
                          if (filtered.isEmpty)
                            const HorizonInlineEmpty(
                                'لا توجد تعارضات ضمن التصفية.'),
                        ],
                        for (final conflict in filtered.skip(index * 8).take(8))
                          ShareResolutionConflictCard(
                              key: ValueKey(conflict.id),
                              conflict: conflict,
                              choice: choices[conflict.id],
                              onChoice:
                                  busy ? null : (v) => _choose(conflict.id, v)),
                        if (pages > 1)
                          Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                    onPressed: busy || index == 0
                                        ? null
                                        : () =>
                                            setState(() => page = index - 1),
                                    child: const Text('السابق')),
                                Text('${index + 1} / $pages'),
                                TextButton(
                                    onPressed: busy || index + 1 >= pages
                                        ? null
                                        : () =>
                                            setState(() => page = index + 1),
                                    child: const Text('التالي'))
                              ]),
                        if (showResult && p.ready) ...[
                          const Divider(),
                          Text('النتيجة المعتمدة للمعاينة فقط',
                              style: Theme.of(context).textTheme.titleMedium),
                          SelectableText(p.title!),
                          Container(
                              padding:
                                  KnowledgeEditorDesign.padding(context, 12),
                              decoration: BoxDecoration(
                                  border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant),
                                  borderRadius: KnowledgeEditorDesign.radius(
                                      context, 12)),
                              child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxHeight: 320),
                                  child: SingleChildScrollView(
                                      child: SelectableText(p.markdown!)))),
                          const Text(
                              'الحفظ ينشئ مراجعة جديدة فقط إذا لم تتغير المراجعة أو الصلاحية.')
                        ],
                        if (!showResult)
                          FilledButton.icon(
                              onPressed: busy || !allChosen ? null : _load,
                              icon: const Icon(Icons.preview_outlined),
                              label: const Text('معاينة النتيجة من الخادم')),
                      ],
                    ]))),
            actions: [
              TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('إغلاق')),
              if (!invalid && p != null && p.ready && showResult)
                FilledButton.icon(
                    onPressed: busy ? null : _commit,
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('اعتماد وحفظ'))
            ]));
  }
}
