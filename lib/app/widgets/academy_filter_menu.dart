import 'package:flutter/material.dart';
import 'academy_premium_menu.dart';

/// One reusable, RTL-aware filter chip + menu for all academy modules.
/// The parent retains the current value and persistence policy.
class AcademyFilterMenu<T> extends StatelessWidget {
  const AcademyFilterMenu(
      {super.key,
      required this.tooltip,
      required this.value,
      required this.options,
      required this.onSelected,
      this.icon,
      this.emptyLabel});

  final String tooltip;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;
  final IconData? icon;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentLabel = options[value] ?? emptyLabel ?? tooltip;
    return PopupMenuButton<T>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      constraints:
          const BoxConstraints(minWidth: 210, maxWidth: 350, maxHeight: 380),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final entry in options.entries)
          AcademyPremiumMenu.action<T>(
              entry.key,
              entry.value,
              entry.key == value
                  ? Icons.check_circle_outline_rounded
                  : Icons.radio_button_unchecked_rounded,
              selected: entry.key == value),
      ],
      child: Tooltip(
          message: tooltip,
          child: Semantics(
            button: true,
            label: '$tooltip: $currentLabel',
            child: Chip(
              backgroundColor: scheme.primary.withValues(alpha: .065),
              side: BorderSide(color: scheme.primary.withValues(alpha: .28)),
              avatar: icon == null
                  ? null
                  : Icon(icon, size: 18, color: scheme.primary),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 210),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text(currentLabel,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 5),
                  Icon(Icons.keyboard_arrow_down_rounded,
                      size: 18, color: scheme.primary),
                ]),
              ),
            ),
          )),
    );
  }
}
