import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_sections.dart';
import 'knowledge_account_fence.dart';

class TemplateSectionsDialog extends StatefulWidget {
  const TemplateSectionsDialog(
      {super.key,
      required this.sections,
      required this.limit,
      required this.account});
  final TemplateSections sections;
  final int limit;
  final String? account;
  @override
  State<TemplateSectionsDialog> createState() => _SectionsState();
}

class _SectionsState extends State<TemplateSectionsDialog> {
  late final order = widget.sections.sections.map((s) => s.index).toList();
  String? error;
  void move(int i, int j) => setState(() {
        final value = order.removeAt(i);
        order.insert(j, value);
        error = null;
      });
  String compose() => widget.sections.reorder(order, limit: widget.limit);
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('ترتيب أقسام القالب الأصلية'),
          content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    const Text(
                        'يظل العنوان الرئيسي والمقدمة ثابتين. يتحرك كل عنوان ## مع محتواه وعناوينه الفرعية. لا يُحذف قسم ولا تُعدّل نصوص الأقسام.'),
                    for (var i = 0; i < order.length; i++)
                      Card(
                          child: ListTile(
                              title: Text(
                                  widget.sections.sections[order[i]].title),
                              subtitle: Text(
                                  '${widget.sections.sections[order[i]].text.length} حرفًا'),
                              trailing: Wrap(children: [
                                IconButton(
                                    tooltip: 'أعلى',
                                    onPressed:
                                        i == 0 ? null : () => move(i, i - 1),
                                    icon: const Icon(Icons.arrow_upward)),
                                IconButton(
                                    tooltip: 'أسفل',
                                    onPressed: i + 1 == order.length
                                        ? null
                                        : () => move(i, i + 1),
                                    icon: const Icon(Icons.arrow_downward))
                              ]))),
                    OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final text = compose();
                            await showDialog<void>(
                                context: context,
                                builder: (ctx) => KnowledgeAccountFence(
                                    account: widget.account,
                                    child: AlertDialog(
                                        title: const Text('معاينة الترتيب'),
                                        content: SizedBox(
                                            width: 620,
                                            child: SingleChildScrollView(
                                                child: SelectableText(text))),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx),
                                              child: const Text('رجوع'))
                                        ])));
                          } on FormatException catch (e) {
                            if (mounted) setState(() => error = e.message);
                          }
                        },
                        icon: const Icon(Icons.preview_outlined),
                        label: const Text('معاينة الترتيب')),
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () {
                  try {
                    Navigator.pop(context, compose());
                  } on FormatException catch (e) {
                    setState(() => error = e.message);
                  }
                },
                child: const Text('اعتماد ترتيب المسودة'))
          ]);
}
