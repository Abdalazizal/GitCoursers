import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_bulk_fields.dart';
import '../../../core/knowledge/editor/template_field_inspection.dart';

class TemplateBulkFieldsDialog extends StatefulWidget {
  const TemplateBulkFieldsDialog(
      {super.key, required this.source, required this.limit});
  final String source;
  final int limit;
  @override
  State<TemplateBulkFieldsDialog> createState() => _BulkState();
}

class _BulkState extends State<TemplateBulkFieldsDialog> {
  late final counts = TemplateFieldInspection.occurrences(widget.source);
  final changes = <String, String>{};
  String query = '';
  int visible = 30;
  String? error;
  bool confirmed = false;
  void preview() {
    try {
      TemplateBulkFields.rename(widget.source, changes, limit: widget.limit);
      setState(() {
        confirmed = true;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        error = e.message;
        confirmed = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = counts.keys
        .where((n) => n.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return AlertDialog(
        title: const Text('إعادة تسمية جماعية للحقول'),
        content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  const Text(
                      'غيّر عدة أسماء معًا في عملية واحدة. يدعم تبديل اسمين دون دمجهما. التغييرات لا تُحفظ إلا بعد اعتماد المسودة.'),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'بحث عن الحقول'),
                      onChanged: (v) => setState(() {
                            query = v;
                            visible = 30;
                          })),
                  Text('الحقول المعدلة: ${changes.length} / 100'),
                  for (final name in fields.take(visible))
                    Padding(
                        key: ValueKey(name),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: TextFormField(
                            initialValue: changes[name] ?? name,
                            maxLength: 60,
                            decoration: InputDecoration(
                                labelText: name,
                                helperText: '${counts[name]} موضع'),
                            onChanged: (v) => setState(() {
                                  if (v == name) {
                                    changes.remove(name);
                                  } else {
                                    changes[name] = v;
                                  }
                                  confirmed = false;
                                  error = null;
                                }))),
                  if (fields.length > visible)
                    TextButton(
                        onPressed: () => setState(() => visible += 30),
                        child: const Text('عرض المزيد')),
                  OutlinedButton.icon(
                      onPressed: changes.isEmpty ? null : preview,
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('فحص خطة التغيير')),
                  if (confirmed) ...[
                    const Text('الخطة صالحة؛ راجع الأسماء قبل الاعتماد.'),
                    for (final e in changes.entries)
                      ListTile(
                          dense: true,
                          title: Text(e.key),
                          subtitle: Text(e.value),
                          leading: const Icon(Icons.arrow_forward))
                  ],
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
              onPressed: confirmed
                  ? () =>
                      Navigator.pop(context, Map<String, String>.of(changes))
                  : null,
              child: const Text('اعتماد التغييرات'))
        ]);
  }
}
