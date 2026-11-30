import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'document_conflict_detail.dart';
import 'knowledge_account_fence.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_document_resolution.dart';
import '../../../core/knowledge/editor/document_conflict_index.dart';

class DocumentSyncPreview extends StatefulWidget {
  const DocumentSyncPreview(
      {super.key, required this.plan, required this.account});
  final KnowledgeDocumentResolution plan;
  final String account;
  @override
  State<DocumentSyncPreview> createState() => _DocumentSyncPreviewState();
}

class _DocumentSyncPreviewState extends State<DocumentSyncPreview> {
  late DocumentConflictIndex index;
  String query = '';
  bool contentOnly = false;
  int limit = 20;
  @override
  void initState() {
    super.initState();
    index = DocumentConflictIndex(widget.plan);
  }

  @override
  void didUpdateWidget(covariant DocumentSyncPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan != widget.plan) {
      index = DocumentConflictIndex(widget.plan);
      limit = 20;
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan,
        items = index.filter(query, contentOnly: contentOnly);
    return KnowledgeAccountFence(
        account: widget.account,
        child: AlertDialog(
            title: const Text('معاينة مزامنة المستندات'),
            content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          'بعد الدمج: ${plan.documents.length} مستندًا • نسخ تعارض: ${plan.copies.length}'),
                      const Text(
                          'تحفظ المعاينة الأصل السحابي وتضع المحتوى المحلي المختلف في نسخة مستقلة. لا يحذف أي مستند. بعد التأكيد تُحفظ السحابة أولًا، ثم تُطبّق النتيجة محليًا إذا لم تتغير البيانات أو الحساب.'),
                      if (index.items.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            decoration: const InputDecoration(
                                labelText:
                                    'بحث في التعارضات بالعنوان أو المجلد',
                                prefixIcon: Icon(Icons.search)),
                            onChanged: (v) => setState(() {
                                  query = v;
                                  limit = 20;
                                })),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('اختلافات محتوى النص فقط'),
                            value: contentOnly,
                            onChanged: (v) => setState(() {
                                  contentOnly = v;
                                  limit = 20;
                                })),
                        Text(
                            'عرض ${items.take(limit).length} من ${items.length} نتيجة (${index.items.length} إجمالًا)'),
                        for (final item in items.take(limit))
                          ExpansionTile(
                              key: ValueKey(item.originalId),
                              leading: const Icon(Icons.compare_arrows),
                              title: Text(item.local['title'] as String),
                              subtitle: Text(item.contentChanged
                                  ? 'اختلاف في النص'
                                  : 'اختلاف في البيانات الوصفية أو المراجعات'),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: DocumentConflictDetail(
                                        cloud: item.cloud, local: item.local))
                              ]),
                        if (items.length > limit)
                          OutlinedButton(
                              onPressed: () => setState(() => limit += 20),
                              child: const Text('عرض المزيد')),
                        if (items.isEmpty)
                          const HorizonInlineEmpty('لا توجد نتائج مطابقة.'),
                        const Text(
                            'التصفية تخص العرض فقط؛ سيشمل الاعتماد جميع التعارضات.'),
                      ],
                    ]))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('اعتماد النسختين والمزامنة'))
            ]));
  }
}
