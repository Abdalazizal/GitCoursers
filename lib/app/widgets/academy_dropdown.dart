import 'package:flutter/material.dart';

import 'academy_design_metrics.dart';
import 'academy_search_select_dialog.dart';

/// The one dropdown behaviour for the whole app (V6.207 unification).
///
/// Same parameters as Flutter's `DropdownButtonFormField`, so every screen
/// switched by renaming, plus what every list in the app now gets:
/// - a value that is no longer among the items (a deleted record, an old
///   setting) shows as empty instead of crashing the screen;
/// - duplicate item values keep the first item instead of asserting;
/// - one look: rounded menu, theme colours, arrow in the primary colour,
///   bounded menu height, labels truncated instead of overflowing;
/// - more than [searchThreshold] items whose labels are plain text open a
///   search dialog instead of a long scrolling menu.
class AcademyDropdownFormField<T> extends StatelessWidget {
  const AcademyDropdownFormField(
      {super.key,
      required this.items,
      required this.onChanged,
      this.initialValue,
      this.decoration,
      this.isExpanded = true,
      this.validator,
      this.autofocus = false,
      this.menuMaxHeight,
      this.dropdownColor,
      this.alignment = AlignmentDirectional.centerStart,
      this.borderRadius,
      this.disabledHint,
      this.hint,
      this.selectedItemBuilder,
      this.searchThreshold = 18});

  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final T? initialValue;
  final InputDecoration? decoration;

  /// Kept for call-site compatibility; form dropdowns always fill the field.
  final bool isExpanded;
  final FormFieldValidator<T>? validator;
  final bool autofocus;
  final double? menuMaxHeight;
  final Color? dropdownColor;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;
  final Widget? disabledHint, hint;
  final DropdownButtonBuilder? selectedItemBuilder;
  final int searchThreshold;

  /// Items with unique values, in order (first wins).
  static List<DropdownMenuItem<T>> unique<T>(List<DropdownMenuItem<T>>? items) {
    final seen = <T?>{};
    return [
      for (final item in items ?? <DropdownMenuItem<T>>[])
        if (seen.add(item.value)) item
    ];
  }

  /// [d] without its prefix icon. On a phone the decorative icon in front of
  /// a dropdown took a quarter of a half-width field and cut its value
  /// («كل الحا…»); the label already says what the field is.
  static InputDecoration withoutPrefixIcon(InputDecoration d) =>
      InputDecoration(
          icon: d.icon,
          iconColor: d.iconColor,
          label: d.label,
          labelText: d.labelText,
          labelStyle: d.labelStyle,
          floatingLabelStyle: d.floatingLabelStyle,
          helper: d.helper,
          helperText: d.helperText,
          helperStyle: d.helperStyle,
          helperMaxLines: d.helperMaxLines,
          hintText: d.hintText,
          hint: d.hint,
          hintStyle: d.hintStyle,
          hintTextDirection: d.hintTextDirection,
          hintFadeDuration: d.hintFadeDuration,
          hintMaxLines: d.hintMaxLines,
          maintainHintSize: d.maintainHintSize,
          maintainLabelSize: d.maintainLabelSize,
          error: d.error,
          errorText: d.errorText,
          errorStyle: d.errorStyle,
          errorMaxLines: d.errorMaxLines,
          floatingLabelBehavior: d.floatingLabelBehavior,
          floatingLabelAlignment: d.floatingLabelAlignment,
          isCollapsed: d.isCollapsed,
          isDense: d.isDense,
          contentPadding: d.contentPadding,
          prefix: d.prefix,
          prefixText: d.prefixText,
          prefixStyle: d.prefixStyle,
          suffixIcon: d.suffixIcon,
          suffix: d.suffix,
          suffixText: d.suffixText,
          suffixStyle: d.suffixStyle,
          suffixIconColor: d.suffixIconColor,
          suffixIconConstraints: d.suffixIconConstraints,
          counter: d.counter,
          counterText: d.counterText,
          counterStyle: d.counterStyle,
          filled: d.filled,
          fillColor: d.fillColor,
          focusColor: d.focusColor,
          hoverColor: d.hoverColor,
          errorBorder: d.errorBorder,
          focusedBorder: d.focusedBorder,
          focusedErrorBorder: d.focusedErrorBorder,
          disabledBorder: d.disabledBorder,
          enabledBorder: d.enabledBorder,
          border: d.border,
          enabled: d.enabled,
          semanticCounterText: d.semanticCounterText,
          alignLabelWithHint: d.alignLabelWithHint,
          constraints: d.constraints,
          visualDensity: d.visualDensity);

  /// The plain text of an item, or null when its child is not a simple Text.
  static String? labelOf(Widget child) {
    if (child is Text) return child.data ?? child.textSpan?.toPlainText();
    if (child is RichText) return child.text.toPlainText();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = unique(items);
    final safeValue =
        list.any((e) => e.value == initialValue) ? initialValue : null;
    final enabled = onChanged != null;
    final labels = <T, String>{};
    var searchable = list.length > searchThreshold && enabled;
    if (searchable) {
      for (final item in list) {
        final label = labelOf(item.child);
        final value = item.value;
        if (label == null || value == null || !item.enabled) {
          searchable = false;
          break;
        }
        labels[value] = label;
      }
    }
    var base = decoration ?? const InputDecoration();
    if (base.prefixIcon != null && MediaQuery.sizeOf(context).width < 600) {
      base = withoutPrefixIcon(base);
    }
    if (searchable) {
      final title = base.labelText ?? base.hintText ?? 'اختر من القائمة';
      return FormField<T>(
          key: ValueKey(('search', title, safeValue)),
          initialValue: safeValue,
          validator: validator,
          builder: (field) => InkWell(
              borderRadius: AcademyDesignMetrics.borderRadius(context),
              onTap: () async {
                final selected = await showDialog<T>(
                    context: context,
                    builder: (_) => AcademySearchSelectDialog<T>(
                        label: title, options: labels, selected: field.value));
                if (selected != null &&
                    field.mounted &&
                    context.mounted &&
                    labels.containsKey(selected)) {
                  field.didChange(selected);
                  onChanged?.call(selected);
                }
              },
              child: InputDecorator(
                  isEmpty: field.value == null,
                  decoration: base.copyWith(
                      errorText: field.errorText,
                      suffixIcon:
                          Icon(Icons.search_rounded, color: scheme.primary)),
                  child: Text(labels[field.value] ?? '',
                      maxLines: 1, overflow: TextOverflow.ellipsis))));
    }
    return DropdownButtonFormField<T>(
      initialValue: safeValue,
      isExpanded: true,
      autofocus: autofocus,
      menuMaxHeight: menuMaxHeight ?? 420,
      dropdownColor: dropdownColor ?? Theme.of(context).cardColor,
      alignment: alignment,
      borderRadius: borderRadius ?? AcademyDesignMetrics.borderRadius(context),
      icon: Icon(
          enabled
              ? Icons.keyboard_arrow_down_rounded
              : Icons.lock_outline_rounded,
          size: enabled ? null : 17,
          color: enabled ? scheme.primary : scheme.onSurfaceVariant),
      disabledHint: disabledHint ??
          (safeValue == null
              ? null
              : DefaultTextStyle.merge(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  child: list.firstWhere((e) => e.value == safeValue).child)),
      hint: hint,
      selectedItemBuilder: selectedItemBuilder,
      decoration: base,
      validator: validator,
      items: list,
      onChanged: onChanged,
    );
  }
}

/// The unified compact dropdown for toolbars and filter rows (the plain
/// `DropdownButton` before V6.207): same safety and look as
/// [AcademyDropdownFormField], sized to its content unless [isExpanded].
class AcademyDropdown<T> extends StatelessWidget {
  const AcademyDropdown(
      {super.key,
      required this.items,
      required this.onChanged,
      this.value,
      this.isExpanded = false,
      this.hint,
      this.underline});

  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final bool isExpanded;
  final Widget? hint, underline;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = AcademyDropdownFormField.unique(items);
    final safeValue = list.any((e) => e.value == value) ? value : null;
    return DropdownButton<T>(
      value: safeValue,
      items: list,
      onChanged: onChanged,
      isExpanded: isExpanded,
      hint: hint,
      menuMaxHeight: 420,
      dropdownColor: Theme.of(context).cardColor,
      borderRadius: AcademyDesignMetrics.borderRadius(context),
      icon: Icon(Icons.keyboard_arrow_down_rounded, color: scheme.primary),
      underline:
          underline ?? Container(height: 1, color: scheme.outlineVariant),
    );
  }
}
