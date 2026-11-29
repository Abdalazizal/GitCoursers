import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_field_inspection.dart';
import '../../../core/knowledge/knowledge_templates.dart';
import 'knowledge_account_fence.dart';

class TemplateSamplePreviewDialog extends StatefulWidget {
  const TemplateSamplePreviewDialog(
      {super.key, required this.source, required this.limit, this.account});
  final String source;
  final int limit;
  final String? account;
  @override
  State<TemplateSamplePreviewDialog> createState() => _SampleState();
}

class _SampleState extends State<TemplateSamplePreviewDialog> {
  late final fields = TemplateFieldInspection.occurrences(widget.source);
  final values = <String, String>{};
  String query = '';
  String? error;
  Future<void> showPreview() async {
    try {
      final result = TemplateFieldInspection.preview(widget.source, values,
          limit: widget.limit);
      await showDialog<void>(
          context: context,
          builder: (ctx) => KnowledgeAccountFence(
              account: widget.account,
              child: AlertDialog(
                  title: const Text('معاينة تعبئة تجريبية'),
                  content: SizedBox(
                      width: 600,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text('حقول غير معبأة: ${result.missing.length}'),
                            const SizedBox(height: 8),
                            SelectableText(result.text)
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('رجوع'))
                  ])));
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = fields.keys
        .where((n) => n.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return AlertDialog(
        title: const Text('اختبار تعبئة حقول القالب'),
        content: SizedBox(
            width: 580,
            height: 390,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('القيم للتجربة فقط؛ لن تُحفظ أو تُدرج في القالب.'),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'بحث عن حقل'),
                      onChanged: (v) => setState(() => query = v)),
                  const SizedBox(height: 8),
                  Text('الحقول المعروضة: ${names.length} من ${fields.length}'),
                  Expanded(
                      child: ListView.builder(
                          itemCount: names.length,
                          itemBuilder: (context, i) {
                            final n = names[i];
                            return Padding(
                                key: ValueKey(n),
                                padding: const EdgeInsets.only(bottom: 8),
                                child: TextFormField(
                                    initialValue: values[n] ?? '',
                                    maxLength:
                                        KnowledgeTemplates.maxPlaceholderValue,
                                    decoration: InputDecoration(
                                        labelText: '$n (${fields[n]} موضع)'),
                                    onChanged: (v) => values[n] = v));
                          })),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق')),
          FilledButton(onPressed: showPreview, child: const Text('عرض النتيجة'))
        ]);
  }
}
