import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../core/catalog/section_view_preferences.dart';

import '../../../core/errors/academy_error_text.dart';

/// Non-destructive section designer. Changes remain a local preview until Save.
/// Cancel closes without writing any storage key. Restore defaults is also
/// preview-only until saved, so users can safely experiment.
class SectionViewDesigner extends StatefulWidget {
  const SectionViewDesigner(
      {super.key,
      required this.sectionTitle,
      required this.initial,
      required this.onSave,
      this.systemNames = const []});
  final String sectionTitle;
  final SectionViewOptions initial;

  /// Real catalog labels supplied by the host section; display only.
  final List<String> systemNames;
  final Future<void> Function(SectionViewOptions) onSave;

  @override
  State<SectionViewDesigner> createState() => _SectionViewDesignerState();
}

class _SectionViewDesignerState extends State<SectionViewDesigner> {
  late SectionViewOptions draft = widget.initial;
  bool busy = false;
  String previewDevice = 'desktop';
  SectionViewOptions? previousDraft;

  void change(SectionViewOptions value) => setState(() {
        previousDraft = draft;
        draft = value;
      });
  void undoDraft() {
    final previous = previousDraft;
    if (previous == null || busy) return;
    setState(() {
      previousDraft = draft;
      draft = previous;
    });
  }

  Future<void> commit() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onSave(draft);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر حفظ التخصيص: ${describeError(error)}')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blue = theme.colorScheme.primary;
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    final narrow = MediaQuery.sizeOf(context).width < 680;
    Widget fieldTitle(String text, IconData icon) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 15, 0, 7),
        child: Row(children: [
          Icon(icon, size: 18, color: blue),
          const SizedBox(width: 8),
          Text(text,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800))
        ]));
    Widget choice(String label, String value, String current,
            void Function(String) select) =>
        ChoiceChip(
            label: Text(label),
            selected: current == value,
            onSelected: busy ? null : (_) => select(value));
    Widget switchRow(String title, String subtitle, IconData icon, bool value,
            ValueChanged<bool> onValue) =>
        SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(title),
            subtitle: Text(subtitle, maxLines: 2),
            secondary: Icon(icon, color: blue),
            value: value,
            onChanged: busy ? null : onValue);
    final preview = Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              blue.withValues(alpha: .15),
              theme.colorScheme.secondary.withValues(alpha: .07)
            ]),
            borderRadius: AcademyDesignMetrics.scaled(context, 20),
            border: Border.all(color: blue.withValues(alpha: .35))),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Icon(Icons.visibility_outlined, color: blue),
                const SizedBox(width: 8),
                const Expanded(child: Text('معاينة فورية · بيانات القسم')),
                Text(draft.layout == 'list' ? 'قائمة' : 'شبكة',
                    style: theme.textTheme.labelSmall)
              ]),
              const SizedBox(height: 7),
              Wrap(spacing: 5, runSpacing: 5, children: [
                for (final entry in const [
                  ('desktop', 'كمبيوتر'),
                  ('tablet', 'تابلت'),
                  ('phone', 'هاتف')
                ])
                  ChoiceChip(
                      label: Text(entry.$2),
                      selected: previewDevice == entry.$1,
                      onSelected: busy
                          ? null
                          : (_) => setState(() => previewDevice = entry.$1)),
              ]),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, bounds) {
                final requested = draft.layout == 'list'
                    ? 1
                    : (draft.columns == 0 ? 2 : draft.columns).clamp(1, 3);
                final previewWidth = previewDevice == 'phone'
                    ? 195.0
                    : previewDevice == 'tablet'
                        ? 285.0
                        : bounds.maxWidth;
                final usable = previewWidth < bounds.maxWidth
                    ? previewWidth
                    : bounds.maxWidth;
                final columns = usable < 260 ? 1 : requested;
                final width = (usable - (columns - 1) * 9) / columns;
                final radius = draft.cardShape == 'square'
                    ? 7.0
                    : draft.cardShape == 'soft'
                        ? 28.0
                        : 16.0;
                final titles = widget.systemNames.isEmpty
                    ? const ['مساحة التعلم', 'الاختبارات', 'المكتبة']
                    : widget.systemNames.take(4).toList();
                const previewIcons = [
                  Icons.menu_book_outlined,
                  Icons.play_circle_outline,
                  Icons.quiz_outlined,
                  Icons.calendar_month_outlined
                ];
                return Wrap(spacing: 9, runSpacing: 9, children: [
                  for (var i = 0; i < titles.length; i++)
                    SizedBox(
                        width: width,
                        child: Container(
                            height: draft.density == 'compact'
                                ? 51
                                : draft.density == 'airy'
                                    ? 92
                                    : 71,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(radius),
                                color: theme.colorScheme.surface,
                                border: Border.all(
                                    color: blue.withValues(alpha: .25))),
                            child: Row(children: [
                              Icon(previewIcons[i % previewIcons.length],
                                  color: blue, size: 22),
                              if (width > 100) const SizedBox(width: 7),
                              if (width > 100)
                                Expanded(
                                    child: Text(titles[i],
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis))
                            ]))),
                ]);
              }),
            ]));
    final controls =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      fieldTitle('تخطيط العناصر', Icons.dashboard_customize_rounded),
      Wrap(spacing: 8, runSpacing: 7, children: [
        choice('شبكة بطاقات', 'grid', draft.layout,
            (v) => change(draft.copyWith(layout: v))),
        choice('قائمة مفصلة', 'list', draft.layout,
            (v) => change(draft.copyWith(layout: v))),
      ]),
      fieldTitle('كثافة العرض', Icons.view_quilt_rounded),
      Wrap(spacing: 8, runSpacing: 7, children: [
        for (final pair in [
          ('airy', 'مريح'),
          ('balanced', 'متوازن'),
          ('compact', 'مكثف'),
          ('ultra', 'فائق')
        ])
          choice(pair.$2, pair.$1, draft.density,
              (v) => change(draft.copyWith(density: v))),
      ]),
      fieldTitle('عدد الأعمدة', Icons.grid_view_rounded),
      Wrap(spacing: 8, runSpacing: 7, children: [
        for (final n in [0, 1, 2, 3, 4])
          ChoiceChip(
              label: Text(n == 0 ? 'تلقائي' : '$n'),
              selected: draft.columns == n,
              onSelected:
                  busy ? null : (_) => change(draft.copyWith(columns: n))),
      ]),
      fieldTitle('شكل البطاقة', Icons.rounded_corner_rounded),
      Wrap(spacing: 8, runSpacing: 7, children: [
        for (final pair in [
          ('rounded', 'زوايا أنيقة'),
          ('soft', 'زوايا ناعمة'),
          ('square', 'زوايا هندسية')
        ])
          choice(pair.$2, pair.$1, draft.cardShape,
              (v) => change(draft.copyWith(cardShape: v))),
      ]),
      fieldTitle('ترتيب الأنظمة', Icons.sort_rounded),
      Wrap(spacing: 8, children: [
        choice('ترتيب الفهرس', 'catalog', draft.sortOrder,
            (v) => change(draft.copyWith(sortOrder: v))),
        choice('الاسم هجائيًا', 'title', draft.sortOrder,
            (v) => change(draft.copyWith(sortOrder: v))),
        choice('الترتيب الهجائي العكسي', 'reverse', draft.sortOrder,
            (v) => change(draft.copyWith(sortOrder: v))),
      ]),
      const Divider(height: 24),
      switchRow(
          'واجهة الترحيب',
          'إظهار أو إخفاء بانر القسم الكبير.',
          Icons.auto_awesome_rounded,
          draft.showHero,
          (v) => change(draft.copyWith(showHero: v))),
      switchRow(
          'أوصاف الأنظمة',
          'اعرض شرحًا مختصرًا تحت كل نظام.',
          Icons.subject_rounded,
          draft.showDetails,
          (v) => change(draft.copyWith(showDetails: v))),
      switchRow(
          'البحث داخل القسم',
          'إظهار حقل البحث والتصفية.',
          Icons.manage_search_rounded,
          draft.showSearch,
          (v) => change(draft.copyWith(showSearch: v))),
      switchRow(
          'الخريطة التفاعلية',
          'عرض أو إخفاء مخطط الأنظمة.',
          Icons.account_tree_rounded,
          draft.showMap,
          (v) => change(draft.copyWith(showMap: v))),
      switchRow(
          'تأثيرات الحركة',
          'أوقف تأثير التحويم لتحسين أداء الأجهزة الضعيفة.',
          Icons.auto_awesome_motion_rounded,
          draft.animateCards,
          (v) => change(draft.copyWith(animateCards: v))),
      const SizedBox(height: 10),
    ]);
    return Dialog(
      insetPadding:
          EdgeInsets.symmetric(horizontal: narrow ? 10 : 26, vertical: 18),
      shape: RoundedRectangleBorder(
          borderRadius: AcademyDesignMetrics.scaled(context, 26)),
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 780),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                padding: EdgeInsets.all(narrow ? 16 : 21),
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      theme.colorScheme.primaryContainer,
                      theme.colorScheme.primary,
                      theme.colorScheme.secondary
                    ]),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(26))),
                child: Row(children: [
                  const Icon(Icons.tune_rounded, color: Colors.white, size: 29),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('تخصيص عرض ${widget.sectionTitle}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900)),
                        const Text(
                            'عدّل شكل القسم ثم احفظ أو ألغِ بدون فقدان البيانات',
                            style: TextStyle(color: Colors.white70))
                      ])),
                  IconButton(
                      tooltip: 'إلغاء التخصيص',
                      onPressed: busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white)),
                ])),
            Flexible(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: narrow || scaler >= 1.5
                        ? Column(children: [preview, controls])
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Expanded(flex: 3, child: controls),
                                const SizedBox(width: 20),
                                Expanded(flex: 2, child: preview)
                              ]))),
            const Divider(height: 1),
            Padding(
                padding: const EdgeInsets.all(12),
                child: HorizonFlow(
                    spacing: 9,
                    runSpacing: 9,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                          onPressed: busy ? null : () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                          label: const Text('إلغاء')),
                      OutlinedButton.icon(
                          onPressed:
                              busy || previousDraft == null ? null : undoDraft,
                          icon: const Icon(Icons.undo_rounded),
                          label: const Text('تراجع خطوة')),
                      OutlinedButton.icon(
                          onPressed: busy || draft.sameAs(widget.initial)
                              ? null
                              : () => change(widget.initial),
                          icon:
                              const Icon(Icons.settings_backup_restore_rounded),
                          label: const Text('إلغاء التعديلات الحالية')),
                      TextButton.icon(
                          onPressed: busy
                              ? null
                              : () => change(const SectionViewOptions()),
                          icon: const Icon(Icons.restart_alt),
                          label: const Text('استعادة الافتراضي')),
                      FilledButton.icon(
                          onPressed: busy ? null : commit,
                          icon: busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.save_outlined),
                          label: const Text('حفظ التخصيص')),
                    ])),
          ])),
    );
  }
}
