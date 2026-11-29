import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_preview_settings.dart';
import 'knowledge_editor_design.dart';

class DocumentPreviewControls extends StatelessWidget {
  const DocumentPreviewControls(
      {super.key, required this.value, required this.onChanged});
  final DocumentPreviewSettings value;
  final ValueChanged<DocumentPreviewSettings> onChanged;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: KnowledgeEditorDesign.padding(context, 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('تكبير النص', style: Theme.of(context).textTheme.labelLarge),
            Wrap(spacing: 6, children: [
              for (final s in DocumentPreviewSettings.scales)
                ChoiceChip(
                    label: Text('${(s * 100).round()}%'),
                    selected: value.safeTextScale == s,
                    onSelected: (_) => onChanged(value.copyWith(textScale: s)))
            ]),
            Text('الكتل في الصفحة',
                style: Theme.of(context).textTheme.labelLarge),
            Wrap(spacing: 6, children: [
              for (final n in DocumentPreviewSettings.pageSizes)
                ChoiceChip(
                    label: Text('$n'),
                    selected: value.safePageSize == n,
                    onSelected: (_) => onChanged(value.copyWith(pageSize: n)))
            ]),
            Text('تباعد الكتل', style: Theme.of(context).textTheme.labelLarge),
            Wrap(spacing: 6, children: [
              for (final s in const [
                (0.8, 'متقارب'),
                (1.0, 'متوازن'),
                (1.4, 'واسع')
              ])
                ChoiceChip(
                    label: Text(s.$2),
                    selected: value.safeSpacing == s.$1,
                    onSelected: (_) => onChanged(value.copyWith(spacing: s.$1)))
            ]),
            TextButton(
                onPressed: () => onChanged(const DocumentPreviewSettings()),
                child: const Text('إعادة إعدادات القراءة'))
          ])));
}
