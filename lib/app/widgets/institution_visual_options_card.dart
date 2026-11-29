import 'package:flutter/material.dart';
import '../institution_visual_options.dart';
import '../institution_visual_profile.dart';
import 'institution_visual_preview.dart';

class InstitutionVisualOptionsCard extends StatefulWidget {
  const InstitutionVisualOptionsCard(
      {super.key,
      required this.current,
      required this.globalRadius,
      required this.onSave});
  final InstitutionVisualOptions current;
  final double globalRadius;
  final Future<void> Function(InstitutionVisualOptions) onSave;
  @override
  State<InstitutionVisualOptionsCard> createState() => _OptionsState();
}

class _OptionsState extends State<InstitutionVisualOptionsCard> {
  late InstitutionVisualOptions draft;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    draft = widget.current;
  }

  @override
  void didUpdateWidget(covariant InstitutionVisualOptionsCard old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current && !saving) draft = widget.current;
  }

  void update(
          {String? palette,
          String? spacing,
          double? radius,
          bool inherit = false}) =>
      setState(() => draft = InstitutionVisualOptions(
          palette: palette ?? draft.palette,
          spacing: spacing ?? draft.spacing,
          radius: inherit ? null : radius ?? draft.radius));
  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await widget.onSave(draft);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ التخصيص المؤسسي محليًا')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تعذر حفظ التخصيص')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = draft.radiusFor(widget.globalRadius);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('استوديو التخصيص المؤسسي',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text(
                      'إعدادات مستقلة للنمط الثلجي، محفوظة على هذا الجهاز. لا تغير هوية التطبيق العامة.'),
                  const SizedBox(height: 12),
                  const Text('لوحة الألوان'),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final p in InstitutionVisualOptions.palettes.entries)
                      ChoiceChip(
                          label: Text(p.value),
                          selected: draft.palette == p.key,
                          onSelected:
                              saving ? null : (_) => update(palette: p.key))
                  ]),
                  const SizedBox(height: 12),
                  const Text('تباعد العناصر'),
                  Wrap(spacing: 8, children: [
                    for (final s in InstitutionVisualOptions.spacings.entries)
                      ChoiceChip(
                          label: Text(s.value),
                          selected: draft.spacing == s.key,
                          onSelected:
                              saving ? null : (_) => update(spacing: s.key))
                  ]),
                  SwitchListTile(
                      title: const Text('استدارة مستقلة للبطاقات والحقول'),
                      value: draft.radius != null,
                      onChanged: saving
                          ? null
                          : (v) =>
                              update(radius: v ? radius : null, inherit: !v)),
                  if (draft.radius != null)
                    Slider(
                        min: 8,
                        max: 30,
                        divisions: 22,
                        value: radius,
                        label: radius.round().toString(),
                        onChanged: saving ? null : (v) => update(radius: v)),
                  InstitutionVisualPreview(
                      profile: InstitutionVisualProfile('snow', draft),
                      globalRadius: widget.globalRadius),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                      onPressed: saving ? null : save,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('حفظ التخصيص')),
                  OutlinedButton(
                      onPressed: saving
                          ? null
                          : () => setState(
                              () => draft = const InstitutionVisualOptions()),
                      child: const Text('إعادة الافتراضيات للمعاينة')),
                ])));
  }
}
