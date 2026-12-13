import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';

import '../../core/academy/academy_domain_extensions.dart';

/// Edits typed values for one local field; persistence and authorization belong
/// to the caller. Nothing is written until the whole form validates.
class DomainValuesEditor extends StatefulWidget {
  const DomainValuesEditor(
      {super.key, required this.schema, required this.initial});
  final List<Map<String, dynamic>> schema;
  final Map<String, dynamic> initial;

  @override
  State<DomainValuesEditor> createState() => _DomainValuesEditorState();
}

class _DomainValuesEditorState extends State<DomainValuesEditor> {
  late final Map<String, dynamic> values =
      Map<String, dynamic>.from(widget.initial);
  final controllers = <String, TextEditingController>{};
  String? error;

  @override
  void initState() {
    super.initState();
    for (final field in widget.schema) {
      final type = field['type'];
      if (type == 'text' || type == 'number' || type == 'date') {
        final key = field['key'] as String;
        controllers[key] =
            TextEditingController(text: values[key]?.toString() ?? '');
      }
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final candidate = Map<String, dynamic>.from(values);
    for (final field in widget.schema) {
      final key = field['key'] as String;
      final type = field['type'];
      final controller = controllers[key];
      if (controller != null) {
        final text = controller.text.trim();
        if (text.isEmpty) {
          candidate.remove(key);
        } else if (type == 'number') {
          candidate[key] = num.tryParse(text) ?? text;
        } else {
          candidate[key] = text;
        }
      }
    }
    final problems =
        AcademyDomainExtensions.valuesIssues(widget.schema, candidate);
    if (problems.isNotEmpty) {
      setState(() => error = problems.join('، '));
      return;
    }
    Navigator.pop(context, candidate);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('قيم الحقول المخصصة للمجال'),
        content: SizedBox(
            width: 530,
            child: SingleChildScrollView(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'قيم محلية مرتبطة بمعرّف المجال. لا تمنح اعتمادًا أو إنجازًا تعليميًا.'),
                for (final field in widget.schema)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: _input(field),
                  ),
                if (error != null)
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
              ],
            ))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: _submit,
              child: const Text('تحقق واعتمد التعديل المحلي')),
        ],
      );

  Widget _input(Map<String, dynamic> field) {
    final key = field['key'] as String;
    final title = '${field['label']}${field['required'] == true ? ' *' : ''}';
    switch (field['type']) {
      case 'boolean':
        return SwitchListTile(
            title: Text(title),
            value: values[key] == true,
            onChanged: (value) => setState(() => values[key] = value));
      case 'choice':
        final options = (field['options'] as List).cast<String>();
        return AcademyDropdownFormField<String>(
          isExpanded: true,
          initialValue:
              options.contains(values[key]) ? values[key] as String? : null,
          decoration: InputDecoration(
              labelText: title, border: const OutlineInputBorder()),
          items: [
            for (final option in options)
              DropdownMenuItem(value: option, child: Text(option))
          ],
          onChanged: (value) => setState(() {
            if (value == null) {
              values.remove(key);
            } else {
              values[key] = value;
            }
          }),
        );
      case 'date':
        return AcademyDateField(
            controller: controllers[key]!,
            label: title,
            decoration: const InputDecoration(border: OutlineInputBorder()));
      default:
        return TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: controllers[key],
          keyboardType: field['type'] == 'number'
              ? const TextInputType.numberWithOptions(
                  decimal: true, signed: true)
              : TextInputType.text,
          decoration: InputDecoration(
              labelText: title, border: const OutlineInputBorder()),
        );
    }
  }
}
