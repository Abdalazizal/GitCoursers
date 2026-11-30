import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_collaboration_client.dart';
import '../../../core/knowledge/knowledge_receipt_history.dart';
import '../../../core/knowledge/knowledge_share_edit_receipt.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'knowledge_account_fence.dart';

class ShareReceiptHistoryDialog extends StatefulWidget {
  const ShareReceiptHistoryDialog(
      {super.key, required this.client, required this.id, required this.guard});
  final KnowledgeCollaborationClient client;
  final String id;
  final bool Function() guard;
  @override
  State<ShareReceiptHistoryDialog> createState() => _HistoryState();
}

class _HistoryState extends State<ShareReceiptHistoryDialog> {
  KnowledgeReceiptHistory? page;
  final cursors = <int?>[null];
  bool busy = false;
  String error = '';
  bool get active => mounted && widget.guard() && widget.client.sameAccount;
  @override
  void initState() {
    super.initState();
    _load(null);
  }

  Future<void> _load(int? before,
      {bool push = false, bool back = false}) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final next =
          await widget.client.receiptHistory(widget.id, before: before);
      if (!active) return;
      setState(() {
        page = next;
        error = '';
        if (push) cursors.add(before);
        if (back) cursors.removeLast();
      });
    } catch (_) {
      if (active) {
        setState(() => error = 'تعذر قراءة السجل؛ تحقق من الصلاحية والاتصال.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _row(KnowledgeShareEditReceipt r) => Card(
      child: ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: Text('العملية ${r.sequence} — المراجعة ${r.resultRevision}'),
          subtitle: SelectableText(r.operationId ?? ''),
          trailing: r.matchesCurrent
              ? const Icon(Icons.check_circle_outline)
              : null));
  @override
  Widget build(BuildContext context) => KnowledgeAccountFence(
      account: widget.client.uid,
      child: AlertDialog(
          title: const Text('سجل إيصالات التحرير'),
          content: SizedBox(
              width: 600,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                        'آخر 51 إيصالًا كحد أقصى، للحساب الحالي فقط. غياب الإيصال لا يثبت فشل الطلب.'),
                    if (busy) const LinearProgressIndicator(),
                    if (error.isNotEmpty) Text(error),
                    if (page != null)
                      Padding(
                          padding: EdgeInsets.all(
                              AcademyDesignMetrics.borderRadius(context)
                                  .topLeft
                                  .x
                                  .clamp(8, 20)
                                  .toDouble()),
                          child:
                              Text('الإيصالات المحتفظ بها: ${page!.retained}')),
                    SizedBox(
                        height: (MediaQuery.sizeOf(context).height * 0.38)
                            .clamp(100.0, 360.0)
                            .toDouble(),
                        child: ListView(children: [
                          if (page?.items.isEmpty == true)
                            const HorizonInlineEmpty(
                                'لا توجد إيصالات في هذه الصفحة.'),
                          ...?(page?.items.map(_row))
                        ])),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                              tooltip: 'الصفحة السابقة',
                              onPressed: busy || cursors.length < 2
                                  ? null
                                  : () => _load(cursors[cursors.length - 2],
                                      back: true),
                              icon: const Icon(Icons.chevron_right)),
                          IconButton(
                              tooltip: 'تحديث',
                              onPressed:
                                  busy ? null : () => _load(cursors.last),
                              icon: const Icon(Icons.refresh)),
                          IconButton(
                              tooltip: 'الصفحة التالية',
                              onPressed: busy || page?.nextCursor == null
                                  ? null
                                  : () => _load(page!.nextCursor, push: true),
                              icon: const Icon(Icons.chevron_left))
                        ]),
                  ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إغلاق'))
          ]));
}
