import 'package:flutter/material.dart';

import '../appearance.dart';
import '../component_style.dart';
import 'horizon_surfaces.dart';

/// Component studio (V6.207 phase 6): one place to choose how every button,
/// card, list row, chip, field and icon badge in the app looks. Each choice
/// is saved at once and applies to every screen; the preview below shows the
/// real components, drawn by the same theme the screens use.
class ComponentStudio extends StatelessWidget {
  const ComponentStudio({super.key, required this.appearance});
  final Appearance appearance;

  Widget _choice<T extends Enum>(BuildContext context, String title,
      String hint, List<T> values, T selected, ComponentStyle Function(T) apply,
      {Map<T, IconData> icons = const {}}) {
    final theme = Theme.of(context);
    return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          Text(hint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final v in values)
              ChoiceChip(
                  avatar: icons[v] == null ? null : Icon(icons[v], size: 18),
                  label: Text(ComponentStyle.labels[v]!),
                  selected: v == selected,
                  onSelected: (_) => appearance.updateComponents(apply(v))),
          ]),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final c = appearance.components;
    final theme = Theme.of(context);
    // Preview controls answer with a short note instead of doing nothing.
    void preview() => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
          duration: Duration(seconds: 1),
          content: Text('معاينة فقط: هكذا يبدو العنصر في الشاشات')));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const HorizonSectionHeader(
          title: 'المكونات والأزرار',
          icon: Icons.widgets_outlined,
          subtitle:
              'كل اختيار هنا يغيّر كل الأزرار والبطاقات والقوائم والحقول في كل شاشات التطبيق فورًا، ويُحفظ على هذا الجهاز.'),
      HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _choice(
            context,
            'شكل الأزرار',
            'يشمل الأزرار والرقائق وأزرار التبديل.',
            ButtonShape.values,
            c.buttonShape,
            (v) => c.copyWith(buttonShape: v),
            icons: const {
              ButtonShape.rounded: Icons.rounded_corner,
              ButtonShape.pill: Icons.radio_button_unchecked,
              ButtonShape.square: Icons.crop_square,
            }),
        _choice(
            context,
            'حجم الأزرار والحقول',
            'الحجم المرئي؛ هدف اللمس يبقى 48 نقطة على الأقل.',
            ControlSize.values,
            c.controlSize,
            (v) => c.copyWith(controlSize: v)),
        _choice(context, 'البطاقات واللوحات', 'كيف تُرسم كل البطاقات.',
            CardStyle.values, c.cardStyle, (v) => c.copyWith(cardStyle: v),
            icons: const {
              CardStyle.soft: Icons.layers_outlined,
              CardStyle.outlined: Icons.check_box_outline_blank,
              CardStyle.flat: Icons.rectangle_outlined,
            }),
        _choice(context, 'كثافة العرض', 'المسافات داخل القوائم والحقول.',
            UiDensity.values, c.density, (v) => c.copyWith(density: v)),
        _choice(
            context,
            'شارات الأيقونات',
            'المربعات الصغيرة حول أيقونات الصفوف والعناوين.',
            BadgeStyle.values,
            c.badgeStyle,
            (v) => c.copyWith(badgeStyle: v)),
        _choice(context, 'الخط', 'خط الأكاديمية العربي المدمج، أو خط الجهاز.',
            Typeface.values, c.typeface, (v) => c.copyWith(typeface: v)),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
                onPressed: c == ComponentStyle.defaults
                    ? null
                    : () =>
                        appearance.updateComponents(ComponentStyle.defaults),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('استعادة المكونات الافتراضية'))),
      ])),
      const SizedBox(height: 12),
      Text('معاينة حية', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: preview,
              icon: const Icon(Icons.save_outlined),
              label: const Text('حفظ')),
          OutlinedButton(onPressed: preview, child: const Text('إلغاء')),
          TextButton(onPressed: preview, child: const Text('تفاصيل')),
          IconButton.filledTonal(
              tooltip: 'إضافة',
              onPressed: preview,
              icon: const Icon(Icons.add)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilterChip(
              label: const Text('مفعّل'),
              selected: true,
              onSelected: (_) => preview()),
          FilterChip(
              label: const Text('غير مفعّل'),
              selected: false,
              onSelected: (_) => preview()),
        ]),
        const SizedBox(height: 12),
        const TextField(
            maxLength: 60,
            decoration: InputDecoration(
                labelText: 'حقل نصي', prefixIcon: Icon(Icons.edit_outlined))),
        const SizedBox(height: 8),
        HorizonListRow(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('صف في قائمة'),
            subtitle: const Text('بشارة أيقونة وعنوان ووصف'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: preview),
        const SizedBox(height: 8),
        const HorizonNotice(
            icon: Icons.info_outline,
            title: 'تنبيه',
            body: 'هكذا تظهر الملاحظات في الشاشات.'),
      ])),
    ]);
  }
}
