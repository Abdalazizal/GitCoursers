import 'horizon_flow.dart';
import 'package:flutter/services.dart';
import '../text_limits.dart';
import 'package:flutter/material.dart';
import '../institution_visual_options.dart';
import '../institution_visual_theme.dart';
import 'premium_stat_grid.dart';
import 'reference_design_shell.dart';

class InstitutionVisualControlPreview extends StatefulWidget {
  const InstitutionVisualControlPreview(
      {super.key, required this.options, required this.globalRadius});
  final InstitutionVisualOptions options;
  final double globalRadius;
  @override
  State<InstitutionVisualControlPreview> createState() =>
      _ControlPreviewState();
}

class _ControlPreviewState extends State<InstitutionVisualControlPreview> {
  bool selected = true;
  double progress = .65;
  int choice = 0;
  @override
  Widget build(BuildContext context) {
    final parent = Theme.of(context), options = widget.options;
    final base = parent.copyWith(extensions: [
      ...parent.extensions.values.where((e) => e is! InstitutionVisualTheme),
      InstitutionVisualTheme('snow', widget.globalRadius, options: options)
    ]);
    final theme = InstitutionVisualTheme.resolveFrom(base, legacySnow: true);
    return Theme(
        data: theme,
        child: Builder(
            // Material (not a coloured Container) so the preview's ListTile
            // and switch ink stay visible on the snow background.
            builder: (context) => Material(
                color: options.background,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                        options.radiusFor(widget.globalRadius)),
                    side: BorderSide(color: options.stroke)),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                    padding: EdgeInsets.all(options.verticalPadding),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('معاينة المكونات الفعلية',
                              style: theme.textTheme.titleMedium),
                          const Text(
                              'بيانات وأزرار تجريبية لا تغيّر إعداداتك.'),
                          const PremiumStatGrid(items: [
                            PremiumStat(
                                label: 'مؤشر تجريبي',
                                count: 12,
                                icon: Icons.analytics_outlined),
                            PremiumStat(
                                label: 'عناصر تجريبية',
                                count: 4,
                                icon: Icons.book_outlined)
                          ]),
                          ReferenceActionTiles(actions: [
                            ReferenceQuickAction(
                                label: 'اختيار تجريبي',
                                icon: Icons.dashboard_outlined,
                                selected: choice == 0,
                                onTap: () => setState(() => choice = 0)),
                            ReferenceQuickAction(
                                label: 'اختيار بديل',
                                icon: Icons.folder_outlined,
                                selected: choice == 1,
                                onTap: () => setState(() => choice = 1))
                          ]),
                          const SizedBox(height: 8),
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              decoration: const InputDecoration(
                                  labelText: 'حقل تجريبي',
                                  prefixIcon: Icon(Icons.edit_outlined))),
                          SwitchListTile(
                              value: selected,
                              onChanged: (v) => setState(() => selected = v),
                              title: const Text('مفتاح تجريبي')),
                          Slider(
                              value: progress,
                              onChanged: (v) => setState(() => progress = v)),
                          LinearProgressIndicator(value: progress),
                          HorizonFlow(spacing: 8, runSpacing: 4, children: [
                            FilledButton(
                                onPressed: () async {
                                  await showDialog<void>(
                                      context: context,
                                      builder: (_) => Theme(
                                          data: theme,
                                          child: AlertDialog(
                                              title:
                                                  const Text('نافذة تجريبية'),
                                              content: const Text(
                                                  'عرض فقط؛ لا يُحفظ أي تغيير هنا.'),
                                              actions: [
                                                Builder(
                                                    builder: (ctx) =>
                                                        TextButton(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                    ctx),
                                                            child: const Text(
                                                                'إغلاق')))
                                              ])));
                                },
                                child: const Text('عرض نافذة')),
                            OutlinedButton(
                                onPressed: () => setState(() {
                                      selected = true;
                                      progress = .65;
                                      choice = 0;
                                    }),
                                child: const Text('إعادة المعاينة'))
                          ]),
                        ])))));
  }
}
