import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import 'knowledge_editor_design.dart';

class TemplateDependencyDialog extends StatefulWidget {
  const TemplateDependencyDialog({super.key, required this.rules});
  final List<TemplateFieldRule> rules;
  @override
  State<TemplateDependencyDialog> createState() => _DependencyState();
}

class _DependencyState extends State<TemplateDependencyDialog> {
  String query = '';
  bool dependentOnly = false;
  @override
  Widget build(BuildContext context) {
    final edges = TemplateFieldRules.dependencies(widget.rules);
    List<String> ordered = [];
    String? error;
    try {
      ordered = TemplateFieldRules.dependencyOrder(widget.rules);
    } on FormatException catch (e) {
      error = e.message;
    }
    final results = ordered
        .where((n) =>
            n.toLowerCase().contains(query.trim().toLowerCase()) &&
            (!dependentOnly || edges[n]!.isNotEmpty))
        .toList();
    return AlertDialog(
        title: const Text('خريطة تبعيات النموذج'),
        content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'الحقول ${edges.length} • الروابط ${edges.values.fold<int>(0, (n, v) => n + v.length)}'),
              if (error != null)
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  decoration: const InputDecoration(
                      labelText: 'بحث عن حقل', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => query = v)),
              SwitchListTile(
                  value: dependentOnly,
                  onChanged: (v) => setState(() => dependentOnly = v),
                  title: const Text('الحقول ذات التبعيات فقط')),
              for (final name in results)
                Builder(builder: (ctx) {
                  final sources = edges[name]!.toList()..sort();
                  final dependents = edges.entries
                      .where((e) => e.value.contains(name))
                      .map((e) => e.key)
                      .toList()
                    ..sort();
                  return Card(
                      margin: EdgeInsets.only(
                          bottom: KnowledgeEditorDesign.space(context, 6)),
                      child: ListTile(
                          leading: CircleAvatar(
                              child: Text('${ordered.indexOf(name) + 1}')),
                          title: Text(name),
                          subtitle: Text(
                              'يعتمد على: ${sources.isEmpty ? 'لا شيء' : sources.join('، ')}\nيؤثر في: ${dependents.isEmpty ? 'لا شيء' : dependents.join('، ')}')));
                }),
            ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'))
        ]);
  }
}
