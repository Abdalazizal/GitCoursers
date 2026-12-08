import 'academy_design_metrics.dart';
import 'academy_search_select_dialog.dart';
import 'package:flutter/material.dart';

/// Standard, RTL-aware dropdown for form editors throughout Smart Horizons.
/// Visual presentation follows ThemeData; callers retain their state and
/// validation logic. Keep the legacy DropdownButton/FormField controls themed
/// centrally for existing screens that have not yet migrated to this widget.
class AcademySelectField<T> extends StatelessWidget {
  const AcademySelectField(
      {super.key,
      required this.label,
      required this.value,
      required this.options,
      required this.onChanged,
      this.icon = Icons.tune_rounded,
      this.helperText,
      this.helperMaxLines = 2,
      this.enabled = true,
      this.validator,
      this.menuMaxHeight = 350,
      this.autofocus = false});

  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;
  final IconData icon;
  final String? helperText;
  final int helperMaxLines;
  final bool enabled;
  final double menuMaxHeight;
  final bool autofocus;
  final FormFieldValidator<T>? validator;

  /// Phone width: decorative prefix icons are left out (V6.207 phase 7).
  static bool _compact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 600;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Dynamic form values may disappear when their parent record is removed.
    // Never feed a missing value to DropdownButtonFormField (asserts otherwise).
    final safeValue = options.containsKey(value) ? value : null;
    if (options.length > 18) {
      return FormField<T>(
          key: ValueKey((label, safeValue)),
          initialValue: safeValue,
          validator: validator,
          enabled: enabled,
          builder: (field) => InkWell(
              borderRadius: AcademyDesignMetrics.borderRadius(context),
              onTap: !enabled
                  ? null
                  : () async {
                      final selected = await showDialog<T>(
                          context: context,
                          builder: (_) => AcademySearchSelectDialog<T>(
                              label: label,
                              options: options,
                              selected: field.value));
                      if (selected != null &&
                          field.mounted &&
                          context.mounted &&
                          options.containsKey(selected)) {
                        field.didChange(selected);
                        onChanged(selected);
                      }
                    },
              child: InputDecorator(
                  isEmpty: field.value == null,
                  decoration: InputDecoration(
                      labelText: label,
                      helperText: helperText,
                      helperMaxLines: helperMaxLines,
                      enabled: enabled,
                      errorText: field.errorText,
                      // On a phone the label names the field; the icon cut its value.
                      prefixIcon: _compact(context) ? null : Icon(icon),
                      suffixIcon: Icon(enabled
                          ? Icons.search_rounded
                          : Icons.lock_outline_rounded)),
                  child: Text(options[field.value] ?? 'اختر من القائمة',
                      maxLines: 1, overflow: TextOverflow.ellipsis))));
    }
    return DropdownButtonFormField<T>(
      key: ValueKey((label, safeValue)),
      initialValue: safeValue,
      isExpanded: true,
      autofocus: autofocus,
      menuMaxHeight: menuMaxHeight,
      dropdownColor: Theme.of(context).cardColor,
      alignment: AlignmentDirectional.centerStart,
      borderRadius: AcademyDesignMetrics.borderRadius(context),
      // The dropdown icon occupies the decoration's suffix slot, so a
      // separate suffixIcon is not shown: the icon itself signals the lock.
      icon: enabled
          ? Icon(Icons.keyboard_arrow_down_rounded, color: scheme.primary)
          : Icon(Icons.lock_outline_rounded,
              size: 17, color: scheme.onSurfaceVariant),
      disabledHint: safeValue == null
          ? null
          : Text(options[safeValue]!,
              maxLines: 1, overflow: TextOverflow.ellipsis),
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        helperMaxLines: helperMaxLines,
        prefixIcon:
            _compact(context) ? null : Icon(icon, color: scheme.primary),
      ),
      validator: validator,
      items: options.entries
          .map((entry) => DropdownMenuItem<T>(
                value: entry.key,
                child: Text(entry.value,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ))
          .toList(),
      onChanged: enabled ? onChanged : null,
    );
  }
}
