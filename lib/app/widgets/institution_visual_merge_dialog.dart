import 'package:flutter/material.dart';
import '../institution_visual_options.dart';
import '../institution_visual_merge.dart';
import 'institution_visual_preview.dart';

class InstitutionVisualMergeDialog extends StatefulWidget {
  const InstitutionVisualMergeDialog(
      {super.key,
      required this.merge,
      this.sourceLabel = 'السحابة',
      this.globalRadius = 18});
  final InstitutionVisualMerge merge;
  final String sourceLabel;
  final double globalRadius;
  @override
  State<InstitutionVisualMergeDialog> createState() => _MergeState();
}

class _MergeState extends State<InstitutionVisualMergeDialog> {
  final remoteFields = <String>{};
  static const labels = {
    'mode': 'النمط',
    'palette': 'الألوان',
    'spacing': 'التباعد',
    'radius': 'الاستدارة'
  };
  String describe(String key, Object? value) => switch (key) {
        'mode' => const {
              'legacy': 'الهوية السابقة',
              'snow': 'ثلجي',
              'application': 'مظهر التطبيق'
            }[value] ??
            '—',
        'palette' => InstitutionVisualOptions.palettes[value] ?? '—',
        'spacing' => InstitutionVisualOptions.spacings[value] ?? '—',
        _ => value?.toString() ?? 'وراثة'
      };
  @override
  Widget build(BuildContext context) {
    final m = widget.merge,
        a = m.local.toJson(),
        b = m.remote.toJson(),
        result = m.resolve(remoteFields);
    return AlertDialog(
        title: const Text('دمج خيارات المظهر انتقائيًا'),
        content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(
                      'اختر الحقول التي ستأخذها من ${widget.sourceLabel}. بقية الحقول ستبقى من الجهاز. لا تغيير حتى الاعتماد التالي.'),
                  for (final k in InstitutionVisualMerge.fields)
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(labels[k]!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  if (a[k] == b[k])
                                    Text('متطابق: ${describe(k, a[k])}')
                                  else
                                    Wrap(spacing: 8, runSpacing: 6, children: [
                                      ChoiceChip(
                                          label: Text(
                                              'الجهاز: ${describe(k, a[k])}'),
                                          selected: !remoteFields.contains(k),
                                          onSelected: (_) => setState(
                                              () => remoteFields.remove(k))),
                                      ChoiceChip(
                                          label: Text(
                                              '${widget.sourceLabel}: ${describe(k, b[k])}'),
                                          selected: remoteFields.contains(k),
                                          onSelected: (_) => setState(
                                              () => remoteFields.add(k))),
                                    ]),
                                ]))),
                  const SizedBox(height: 10),
                  InstitutionVisualPreview(
                      profile: result, globalRadius: widget.globalRadius),
                  Text(
                      'الاستدارة الموروثة في المعاينة: ${widget.globalRadius.toStringAsFixed(1)}.'),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, result),
              child: const Text('اعتماد المعاينة'))
        ]);
  }
}
